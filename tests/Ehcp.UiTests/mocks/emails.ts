// Fake EHCP API responses. Only made-up data: no real names or ids.

export type FakeResponse = { status: number; body: unknown };

export function emailRecord(id: string) {
  return {
    id,
    conversationId: 'spec-thread-ui-001',
    direction: 'inbound',
    status: 'Processed',
    receivedDateTime: '2026-11-01T09:00:00Z',
    children: [
      {
        name: 'Alex Example',
        status: 'PendingMatch',
        matchedCaseId: null,
        possibleCaseMatches: [],
      },
    ],
  };
}

// The API problems listed in US-0011 N11, keyed by the wording used in the feature file.
export const apiProblems: Record<string, FakeResponse> = {
  '404 not found': { status: 404, body: { error: 'not found' } },
  '400 bad request': { status: 400, body: { error: 'bad request' } },
  '503 unavailable': { status: 503, body: { error: 'unavailable' } },
  '500 server error': { status: 500, body: { error: 'server error' } },
  '200 with an unexpected body shape': { status: 200, body: { unexpected: true } },
};
