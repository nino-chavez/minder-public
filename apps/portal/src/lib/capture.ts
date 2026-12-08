export type InputOrigin = 'pasted' | 'unknown-text';
export type OriginEvidence = 'paste-event' | 'not-detectable';
export type CaptureIntent = 'arrival' | 'handoff' | 'packing' | 'leave-by' | 'general';

export interface CaptureDraft {
  schemaVersion: 1;
  occurrenceId: string;
  text: string;
  origin: { kind: InputOrigin; evidence: OriginEvidence };
  intentHint: CaptureIntent;
  createdAt: string;
  audioRetained: false;
}

export interface SavedDetailReceipt {
  schemaVersion: 1;
  occurrenceId: string;
  previousDetail?: {
    occurrenceId: string;
    arrival?: string;
    handoff?: string;
    packingItemIds?: string[];
    updatedAt: string;
  };
  savedAt: string;
}

export const captureDraftStorageKey = 'family-plan-capture-draft-v1'; // gitleaks:allow (storage key name, not a secret)
export const savedDetailReceiptStorageKey = 'family-plan-saved-detail-receipt-v1'; // gitleaks:allow (storage key name, not a secret)

export type CaptureAmbiguityCode =
  | 'source-calendar-write-requested'
  | 'sensitive-data-unsupported'
  | 'unclear-field';

export interface CaptureAmbiguity {
  code: CaptureAmbiguityCode;
  message: string;
}

export interface CaptureCandidate {
  field: Exclude<CaptureIntent, 'general'>;
  value: string;
}

export interface CaptureParseResult {
  route: 'deterministic';
  candidate?: CaptureCandidate;
  unresolved: CaptureAmbiguity[];
}

const SOURCE_WRITE_PATTERN = /\b(move|reschedule|cancel|delete)\b/i;
const SENSITIVE_PATTERN = /\b(?:door|gate|alarm|access)\s*(?:code|pin)\b|\b(?:code|pin)\s*(?:is|:)\s*\d{3,}\b/i;

export function createCaptureDraft(input: {
  occurrenceId: string;
  text: string;
  origin: InputOrigin;
  intentHint?: CaptureIntent;
}): CaptureDraft {
  return {
    schemaVersion: 1,
    occurrenceId: input.occurrenceId,
    text: input.text.trim(),
    origin: {
      kind: input.origin,
      evidence: input.origin === 'pasted' ? 'paste-event' : 'not-detectable',
    },
    intentHint: input.intentHint ?? 'general',
    createdAt: new Date().toISOString(),
    audioRetained: false,
  };
}

export function parseCaptureDraft(draft: CaptureDraft): CaptureParseResult {
  if (SENSITIVE_PATTERN.test(draft.text)) {
    return {
      route: 'deterministic',
      unresolved: [{
        code: 'sensitive-data-unsupported',
        message: 'Remove access codes or PINs before continuing. This prototype does not save them.',
      }],
    };
  }

  if (SOURCE_WRITE_PATTERN.test(draft.text)) {
    return {
      route: 'deterministic',
      unresolved: [{
        code: 'source-calendar-write-requested',
        message: 'This sounds like a calendar change. Update the family calendar instead of saving it as a local detail.',
      }],
    };
  }

  if (draft.intentHint === 'general') {
    return {
      route: 'deterministic',
      unresolved: [{
        code: 'unclear-field',
        message: 'Choose whether this is an arrival, handoff, packing, or leave-by detail.',
      }],
    };
  }

  return {
    route: 'deterministic',
    candidate: { field: draft.intentHint, value: draft.text },
    unresolved: [],
  };
}

export function readCaptureDraft(raw: string | null, fallback: CaptureDraft): CaptureDraft {
  if (!raw) return fallback;
  try {
    const value = JSON.parse(raw) as Partial<CaptureDraft>;
    if (
      value.schemaVersion !== 1 ||
      typeof value.occurrenceId !== 'string' ||
      typeof value.text !== 'string' ||
      !value.origin ||
      (value.origin.kind !== 'pasted' && value.origin.kind !== 'unknown-text') ||
      !['arrival', 'handoff', 'packing', 'leave-by', 'general'].includes(value.intentHint ?? '')
    ) return fallback;
    return value as CaptureDraft;
  } catch {
    return fallback;
  }
}

export function readSavedDetailReceipt(raw: string | null): SavedDetailReceipt | undefined {
  if (!raw) return undefined;
  try {
    const value = JSON.parse(raw) as Partial<SavedDetailReceipt>;
    if (value.schemaVersion !== 1 || typeof value.occurrenceId !== 'string' || typeof value.savedAt !== 'string') return undefined;
    return value as SavedDetailReceipt;
  } catch {
    return undefined;
  }
}
