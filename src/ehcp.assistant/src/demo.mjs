// Explicit, test-only mapping. These four Graph REST IDs are Cosmos-safe as supplied.
const prefix = 'AAMkAGJlMmU1MDRiLWJhZWMtNGE5Zi1hMTUwLTYxZGMwNGJlYTJkZgBGAAAAAAByM8OcB8nwTo-SyRT9WKuuBwClW78FKYAwRbvh_OL_XbWlAAAAAAEMAAClW78FKYAwRbvh_OL_XbWlAAAVdvK';
export const demoIds = Object.freeze(['-AAA=', '_AAA=', '9AAA=', '8AAA='].map(suffix => prefix + suffix));
export function demoEmailKey(graphId) {
    return demoIds.includes(graphId) ? graphId : null;
}
export function candidateGroups(record) {
    return record.children.map(child => ({
        ...child,
        possibleCaseMatches: ['PendingMatch', 'Conflict'].includes(child.status)
            ? (child.possibleCaseMatches ?? []) : [],
    }));
}
