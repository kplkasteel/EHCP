using Ehcp.Core;

namespace Ehcp.Infrastructure;

internal static class CosmosIdentifierPredicates
{
    public static void Append(StrongIdentifiers identifiers, string alias,
        ICollection<string> predicates, ICollection<(string Name, object Value)> parameters)
    {
        foreach (IdentifierDefinition definition in StrongIdentifiers.Definitions)
        {
            IReadOnlyList<string> values = identifiers[definition.Type];
            if (values.Count == 0) continue;

            string parameter = "@" + definition.Type;
            parameters.Add((parameter, values));
            // Aliases and property names are supplied by compiled code; incoming values are always parameters.
            if (definition.RootProperty is not null)
                predicates.Add($"ARRAY_CONTAINS({parameter}, UPPER(TRIM({alias}.{definition.RootProperty})))");
            if (definition.AttributeType is null) continue;

            string typeParameter = parameter + "Type";
            parameters.Add((typeParameter, definition.AttributeType.ToUpperInvariant()));
            predicates.Add($"""
                EXISTS (SELECT VALUE a FROM a IN {alias}.attributes WHERE
                  UPPER(TRIM(a.type)) = {typeParameter}
                  AND ARRAY_CONTAINS({parameter}, UPPER(TRIM(a["value"]))))
                """);
        }
    }
}