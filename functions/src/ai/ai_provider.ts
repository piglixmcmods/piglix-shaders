export type AiProviderErrorKind =
  | 'transient'
  | 'permanent'
  | 'quota_exhausted'
  | 'invalid_output';

export class AiProviderError extends Error {
  readonly code: string;
  readonly kind: AiProviderErrorKind;
  readonly provider: string;

  constructor(
    code: string,
    kind: AiProviderErrorKind,
    provider: string,
    message: string,
  ) {
    super(message);
    this.name = 'AiProviderError';
    this.code = code;
    this.kind = kind;
    this.provider = provider;
  }
}

export interface AiGenerationInput {
  systemPrompt: string;
  userPrompt: string;
  currentConfigSummaryJson: string;
}

export interface AiGenerationRawResult {
  rawText: string;
  provider: string;
  modelId: string;
  promptTokens?: number;
  completionTokens?: number;
}

export interface AiProvider {
  readonly name: string;
  readonly modelId: string;
  generatePatchJson(input: AiGenerationInput): Promise<AiGenerationRawResult>;
}
