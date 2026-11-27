namespace Ehcp.Core;

public enum IdentifierType
{
    NhsNumber,
    SynergyId,
    DfeId,
    MosaicId
}

public sealed record IdentifierDefinition(
    IdentifierType Type,
    string DisplayName,
    string IdentityPrefix,
    string? RootProperty,
    string? AttributeType);

public sealed class StrongIdentifiers
{
    // This explicit order preserves both deterministic case IDs and conflict descriptions.
    // Storage names remain independent of enum names so existing JSON does not change.
    public static IReadOnlyList<IdentifierDefinition> Definitions { get; } = Array.AsReadOnly<IdentifierDefinition>(
    [
        new(IdentifierType.NhsNumber, "NHS number", "nhs", "nhsNumber", null),
        new(IdentifierType.SynergyId, "Synergy ID", "case", "caseId", "synergyId"),
        new(IdentifierType.DfeId, "DfE ID", "dfe", null, "dfeId"),
        new(IdentifierType.MosaicId, "Mosaic ID", "mosaic", null, "mosaicId")
    ]);

    private readonly Dictionary<IdentifierType, IReadOnlyList<string>> values;

    private StrongIdentifiers(string? nhsNumber, string? synergyId, IReadOnlyList<CaseAttribute> attributes)
    {
        if (attributes is null || attributes.Any(attribute => attribute is null))
            throw new DocumentValidationException("attributes must be an array without null entries.");

        var primaryValues = new Dictionary<IdentifierType, string?>
        {
            [IdentifierType.NhsNumber] = nhsNumber,
            [IdentifierType.SynergyId] = synergyId
        };

        values = Definitions.ToDictionary(
            definition => definition.Type,
            definition => Values(primaryValues.GetValueOrDefault(definition.Type), attributes, definition.AttributeType));
    }

    public IReadOnlyList<string> this[IdentifierType type] => values.TryGetValue(type, out var identifiers)
        ? identifiers
        : throw new ArgumentOutOfRangeException(nameof(type), type, "Unsupported identifier type.");

    public IReadOnlyList<string> NhsNumbers => this[IdentifierType.NhsNumber];
    public IReadOnlyList<string> SynergyId => this[IdentifierType.SynergyId];
    public IReadOnlyList<string> DfeIds => this[IdentifierType.DfeId];
    public IReadOnlyList<string> MosaicIds => this[IdentifierType.MosaicId];

    public bool HasAny => values.Values.Any(identifiers => identifiers.Count > 0);
    public bool HasConflicts => values.Values.Any(identifiers => identifiers.Count > 1);

    public static StrongIdentifiers From(ExtractedChild child)
    {
        ArgumentNullException.ThrowIfNull(child);
        return new(child.NhsNumber, child.CaseId, child.Attributes);
    }

    public static StrongIdentifiers From(CaseDocument document)
    {
        ArgumentNullException.ThrowIfNull(document);
        return new(document.NhsNumber, document.CaseId, document.Attributes);
    }

    public bool Contradicts(StrongIdentifiers other)
    {
        ArgumentNullException.ThrowIfNull(other);
        return Definitions.Any(definition => Different(this[definition.Type], other[definition.Type]));
    }

    private static bool Different(IReadOnlyList<string> first, IReadOnlyList<string> second) =>
        first.Count > 0 && second.Count > 0 && !first.SequenceEqual(second);

    private static IReadOnlyList<string> Values(
        string? primary, IReadOnlyList<CaseAttribute> attributes, string? type) => Array.AsReadOnly<string>(
    [
        .. attributes
            .Where(attribute => type is not null
                && string.Equals(attribute.Type?.Trim(), type, StringComparison.OrdinalIgnoreCase))
            .Select(attribute => attribute.Value)
            .Prepend(primary)
            .Where(value => !string.IsNullOrWhiteSpace(value))
            .Select(value => value!.Trim().ToUpperInvariant())
            .Distinct(StringComparer.Ordinal)
            .Order(StringComparer.Ordinal)
    ]);
}
