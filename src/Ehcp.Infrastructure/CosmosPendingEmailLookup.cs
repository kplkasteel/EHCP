using System.Globalization;
using System.Runtime.CompilerServices;
using Ehcp.Core;
using Microsoft.Azure.Cosmos;

namespace Ehcp.Infrastructure;

public sealed class CosmosPendingEmailLookup(CosmosClient client, CosmosSettings settings) : IPendingEmailLookup
{
    public async IAsyncEnumerable<string> FindCandidatesAsync(string mailboxId, CaseDocument createdCase,
        string triggeringEmailId, [EnumeratorCancellation] CancellationToken ct)
    {
        ct.ThrowIfCancellationRequested();
        DocumentRules.ValidateId(mailboxId);
        DocumentRules.ValidateId(triggeringEmailId);
        DocumentRules.Validate(createdCase);
        if (!settings.Mailboxes.TryGetValue(mailboxId, out MailboxSettings? mailbox))
            throw new DocumentStoreException(StoreFailure.NotFound);

        QueryDefinition query = CandidateQuery(createdCase, triggeringEmailId);
        using FeedIterator<string> iterator = client.GetContainer(settings.Database, mailbox.EmailsContainer)
            .GetItemQueryIterator<string>(query, requestOptions: new QueryRequestOptions { MaxItemCount = 100 });
        while (iterator.HasMoreResults)
        {
            FeedResponse<string> page;
            try { page = await iterator.ReadNextAsync(ct); }
            catch (CosmosException error)
            {
                throw new DocumentStoreException(StoreFailure.Unavailable, error.Message, error);
            }
            foreach (string id in page) yield return id;
        }
    }

    private static QueryDefinition CandidateQuery(CaseDocument candidate, string triggeringEmailId)
    {
        var predicates = new List<string>();
        var parameters = new List<(string Name, object Value)>();
        CosmosIdentifierPredicates.Append(StrongIdentifiers.From(candidate), "child", predicates, parameters);

        // Initials and shortened first names can match too. A one-letter prefix is deliberately a superset;
        // exact scores and corroboration remain application decisions, never database assumptions.
        string name = Normalize(candidate.Name);
        if (name.Length > 0)
        {
            predicates.Add("STARTSWITH(UPPER(TRIM(child.name)), @namePrefix)");
            parameters.Add(("@namePrefix", name[..1]));
        }
        if (candidate.DateOfBirth is DateOnly dob)
        {
            predicates.Add("child.dateOfBirth = @dob");
            parameters.Add(("@dob", dob.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture)));
        }

        AddRelationships(candidate, predicates, parameters);
        AddAttributes(candidate, predicates, parameters);
        if (predicates.Count == 0)
            throw new DocumentValidationException("Pending lookup requires identifiable case evidence.");

        var query = new QueryDefinition($"""
            SELECT VALUE c.id FROM c
            WHERE c.id != @triggeringEmailId AND c.status = @processed
              AND EXISTS (SELECT VALUE child FROM child IN c.children
                WHERE child.status = @pending AND ({string.Join(" OR ", predicates)}))
            ORDER BY c.id
            """)
            .WithParameter("@triggeringEmailId", triggeringEmailId)
            .WithParameter("@processed", nameof(EmailProcessingStatus.Processed))
            .WithParameter("@pending", nameof(ChildStatus.PendingMatch));
        foreach (var parameter in parameters)
            query.WithParameter(parameter.Name, parameter.Value);
        return query;
    }

    private static void AddRelationships(CaseDocument candidate, ICollection<string> predicates,
        ICollection<(string Name, object Value)> parameters)
    {
        string[] names = Values(candidate.Relationships.Select(item => item.Name));
        string[] emails = Values(candidate.Relationships.Select(item => item.Email));
        if (names.Length == 0 && emails.Length == 0) return;
        predicates.Add("""
            EXISTS (SELECT VALUE r FROM r IN child.relationships WHERE
              ARRAY_CONTAINS(@relationshipNames, UPPER(TRIM(r.name)))
              OR ARRAY_CONTAINS(@relationshipEmails, UPPER(TRIM(r.email))))
            """);
        parameters.Add(("@relationshipNames", names));
        parameters.Add(("@relationshipEmails", emails));
    }

    private static void AddAttributes(CaseDocument candidate, ICollection<string> predicates,
        ICollection<(string Name, object Value)> parameters)
    {
        // These descriptive facts contribute matching evidence; school and arbitrary attributes do not.
        string[] types = ["address", "gp", "parentNeeds", "siblings"];
        foreach (string type in types)
        {
            string[] values = Values(candidate.Attributes.Where(item => Normalize(item.Type) == Normalize(type)).Select(item => item.Value));
            if (values.Length == 0) continue;
            string parameter = "@attribute" + type;
            predicates.Add($"""
                EXISTS (SELECT VALUE a FROM a IN child.attributes WHERE
                  UPPER(TRIM(a.type)) = {parameter}Type
                  AND ARRAY_CONTAINS({parameter}, UPPER(TRIM(a["value"]))))
                """);
            parameters.Add((parameter + "Type", Normalize(type)));
            parameters.Add((parameter, values));
        }
    }

    private static string[] Values(IEnumerable<string?> values) =>
        values.Select(Normalize).Where(value => value.Length > 0).Distinct(StringComparer.Ordinal).ToArray();

    private static string Normalize(string? value) => value?.Trim().ToUpperInvariant() ?? "";
}