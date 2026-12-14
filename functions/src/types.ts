export interface Env {
  DB: D1Database;
  AI: Ai;
  FIREBASE_PROJECT_ID: string;
  EXPERIMENT_VERSION: string;
  ENABLE_SECONDARY_GEMINI?: string;
  GEMINI_API_KEY?: string;
  GEMINI_MODEL?: string;
  ALLOWED_ORIGINS?: string;
  DAILY_NEURONS_SAFETY_CAP?: string;
  MAX_REQUESTS_PER_MINUTE?: string;
  TURNSTILE_SECRET?: string;
  TURNSTILE_REQUIRED_WEB?: string;
}

export type PatchCategory =
  | 'atmosphere'
  | 'lighting'
  | 'fog'
  | 'water'
  | 'colorGrading'
  | 'surface'
  | 'performance'
  | 'biomes';

export type PerformanceImpact = 'low' | 'medium' | 'high';

export type PrimitivePatchValue =
  | string
  | number
  | boolean
  | [number, number, number];

export interface AiPatchChangeItem {
  category: PatchCategory;
  field: string;
  oldValue: PrimitivePatchValue | null;
  newValue: PrimitivePatchValue;
  reason: string;
}

export interface ValidatedAiPatchResponse {
  success: true;
  summary: string;
  changes: AiPatchChangeItem[];
  patch: Record<string, PrimitivePatchValue>;
  warnings: string[];
  performanceImpact: PerformanceImpact;
}

export interface CreditStatusDto {
  userId: string;
  initialCredits: number;
  remainingCredits: number;
  totalUsed: number;
  interestSubmitted: boolean;
  submittedInterested: boolean | null;
  experimentVersion: string;
  quotaAvailable: boolean;
}

export interface GenerateRequestBody {
  prompt: string;
  idempotencyKey?: string;
  currentConfig?: Record<string, unknown>;
  turnstileToken?: string;
}

export interface InterestRequestBody {
  interested: boolean;
}
