import {
  AiProviderError,
  type AiGenerationInput,
  type AiGenerationRawResult,
  type AiProvider,
} from './ai_provider.js';

export const DEFAULT_FREE_GEMINI_MODEL = 'gemini-2.5-flash';

const GEMINI_TIMEOUT_MS = 15_000;
const GEMINI_MAX_OUTPUT_TOKENS = 950;

/**
 * Optional secondary provider using Google Gemini Developer API free tier.
 * Disabled by default; only constructed when ENABLE_SECONDARY_GEMINI === 'true'
 * and GEMINI_API_KEY is explicitly configured in Worker secrets.
 */
export class GeminiProvider implements AiProvider {
  readonly name = 'gemini_free_tier';
  readonly modelId: string;
  private readonly apiKey: string;

  constructor(apiKey: string, modelId = DEFAULT_FREE_GEMINI_MODEL) {
    this.apiKey = apiKey;
    this.modelId = modelId;
  }

  async generatePatchJson(input: AiGenerationInput): Promise<AiGenerationRawResult> {
    if (!this.apiKey.trim()) {
      throw new AiProviderError(
        'GEMINI_UNCONFIGURED',
        'permanent',
        this.name,
        'Gemini API key not configured.',
      );
    }

    const endpoint =
      `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(this.modelId)}:generateContent?key=${encodeURIComponent(this.apiKey)}`;

    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), GEMINI_TIMEOUT_MS);

    try {
      const res = await fetch(endpoint, {
        method: 'POST',
        signal: controller.signal,
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          systemInstruction: {
            parts: [{ text: input.systemPrompt }],
          },
          contents: [
            {
              role: 'user',
              parts: [
                {
                  text: [
                    'UNTRUSTED USER SHADER REQUEST:',
                    `<USER_PROMPT>${input.userPrompt}</USER_PROMPT>`,
                    'CURRENT SHADER SETTINGS SNAPSHOT:',
                    input.currentConfigSummaryJson,
                  ].join('\n'),
                },
              ],
            },
          ],
          generationConfig: {
            temperature: 0.25,
            maxOutputTokens: GEMINI_MAX_OUTPUT_TOKENS,
            responseMimeType: 'application/json',
          },
        }),
      });

      if (res.status === 429) {
        throw new AiProviderError(
          'GEMINI_QUOTA_EXHAUSTED',
          'quota_exhausted',
          this.name,
          'Gemini free-tier quota exhausted.',
        );
      }
      if (res.status === 400 || res.status === 401 || res.status === 403 || res.status === 404) {
        throw new AiProviderError(
          'GEMINI_PERMANENT_ERROR',
          'permanent',
          this.name,
          `Gemini rejected request with status ${res.status}.`,
        );
      }
      if (!res.ok) {
        throw new AiProviderError(
          'GEMINI_TRANSIENT_ERROR',
          'transient',
          this.name,
          `Gemini returned transient HTTP ${res.status}.`,
        );
      }

      const data = (await res.json()) as {
        candidates?: Array<{
          content?: { parts?: Array<{ text?: string }> };
        }>;
      };
      const rawText =
        data.candidates?.[0]?.content?.parts
          ?.map((p) => p.text ?? '')
          .join('')
          .trim() ?? '';

      if (!rawText) {
        throw new AiProviderError(
          'EMPTY_GEMINI_RESPONSE',
          'invalid_output',
          this.name,
          'Gemini returned empty content.',
        );
      }

      return {
        rawText,
        provider: this.name,
        modelId: this.modelId,
      };
    } catch (err) {
      if (err instanceof AiProviderError) throw err;
      throw new AiProviderError(
        'GEMINI_NETWORK_FAILURE',
        'transient',
        this.name,
        'Gemini network failure.',
      );
    } finally {
      clearTimeout(timer);
    }
  }
}
