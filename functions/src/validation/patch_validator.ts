import { VV_FIELD_ALLOWLIST, type FieldRule } from './schema_allowlist.js';
import type {
  AiPatchChangeItem,
  PerformanceImpact,
  PrimitivePatchValue,
  ValidatedAiPatchResponse,
} from '../types.js';

export const MAX_PROMPT_LENGTH = 600;
export const MIN_PROMPT_LENGTH = 5;
export const MAX_PATCH_FIELDS = 22;
export const MAX_PATCH_JSON_BYTES = 12 * 1024;
export const MAX_SNAPSHOT_BYTES = 8 * 1024;
const MAX_JSON_DEPTH = 4;

const FORBIDDEN_KEYS = new Set(['__proto__', 'constructor', 'prototype']);

export class PatchValidationError extends Error {
  readonly code: string;

  constructor(code: string, message: string) {
    super(message);
    this.name = 'PatchValidationError';
    this.code = code;
  }
}

const HEX_COLOR_REGEX = /^#[0-9A-Fa-f]{6}$/;

/**
 * Traverses parsed JSON to reject forbidden prototype-pollution keys and excessive depth.
 */
export function assertSafeJsonStructure(value: unknown, depth = 0): void {
  if (depth > MAX_JSON_DEPTH) {
    throw new PatchValidationError('EXCESSIVE_NESTING', 'JSON nesting depth exceeded safety limit.');
  }
  if (Array.isArray(value)) {
    for (const item of value) {
      assertSafeJsonStructure(item, depth + 1);
    }
    return;
  }
  if (value && typeof value === 'object') {
    for (const key of Object.keys(value as Record<string, unknown>)) {
      if (FORBIDDEN_KEYS.has(key)) {
        throw new PatchValidationError('UNSAFE_OBJECT_KEY', `Forbidden object key "${key}".`);
      }
      assertSafeJsonStructure((value as Record<string, unknown>)[key], depth + 1);
    }
  }
}

export function sanitizeAndValidatePrompt(rawPrompt: unknown): string {
  if (typeof rawPrompt !== 'string') {
    throw new PatchValidationError('INVALID_PROMPT', 'Prompt must be a text string.');
  }
  const cleaned = rawPrompt
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();

  if (cleaned.length < MIN_PROMPT_LENGTH) {
    throw new PatchValidationError(
      'PROMPT_TOO_SHORT',
      `Please enter at least ${MIN_PROMPT_LENGTH} characters describing your shader.`,
    );
  }
  if (cleaned.length > MAX_PROMPT_LENGTH) {
    throw new PatchValidationError(
      'PROMPT_TOO_LONG',
      `Prompt exceeds maximum length of ${MAX_PROMPT_LENGTH} characters.`,
    );
  }
  return cleaned;
}

export function validateCurrentConfigSnapshot(
  raw: unknown,
): Record<string, PrimitivePatchValue> {
  if (raw === undefined || raw === null) return {};
  if (typeof raw !== 'object' || Array.isArray(raw)) {
    throw new PatchValidationError('INVALID_SNAPSHOT', 'currentConfig must be a JSON object.');
  }
  assertSafeJsonStructure(raw);
  const encoded = new TextEncoder().encode(JSON.stringify(raw)).byteLength;
  if (encoded > MAX_SNAPSHOT_BYTES) {
    throw new PatchValidationError('SNAPSHOT_TOO_LARGE', 'currentConfig snapshot exceeded limit.');
  }

  const out: Record<string, PrimitivePatchValue> = {};
  for (const [k, v] of Object.entries(raw as Record<string, unknown>)) {
    if (FORBIDDEN_KEYS.has(k)) {
      throw new PatchValidationError('UNSAFE_OBJECT_KEY', `Forbidden snapshot key "${k}".`);
    }
    const rule = VV_FIELD_ALLOWLIST[k];
    if (!rule) continue;
    try {
      out[k] = validateValueAgainstRule(k, v, rule);
    } catch {
      // Drop malformed client snapshot field rather than letting untrusted values pollute oldValue
    }
  }
  return out;
}

function validateValueAgainstRule(
  path: string,
  value: unknown,
  rule: FieldRule,
): PrimitivePatchValue {
  if (value === null || value === undefined) {
    throw new PatchValidationError('UNEXPECTED_NULL', `${path} cannot be null.`);
  }
  switch (rule.kind) {
    case 'bool': {
      if (typeof value !== 'boolean') {
        throw new PatchValidationError('INVALID_FIELD_TYPE', `${path} must be a boolean.`);
      }
      return value;
    }
    case 'color': {
      if (typeof value !== 'string' || !HEX_COLOR_REGEX.test(value.trim())) {
        throw new PatchValidationError(
          'INVALID_COLOR_VALUE',
          `${path} must be a valid #RRGGBB hex color.`,
        );
      }
      return value.trim().toUpperCase();
    }
    case 'enum': {
      if (typeof value !== 'string' || !rule.enumValues?.includes(value)) {
        throw new PatchValidationError(
          'INVALID_ENUM_VALUE',
          `${path} must be one of: ${(rule.enumValues ?? []).join(', ')}.`,
        );
      }
      return value;
    }
    case 'int': {
      if (typeof value !== 'number' || !Number.isFinite(value) || !Number.isInteger(value)) {
        throw new PatchValidationError('INVALID_INT_VALUE', `${path} must be a finite integer.`);
      }
      if (rule.min !== undefined && value < rule.min) {
        throw new PatchValidationError('OUT_OF_RANGE', `${path} (${value}) is below minimum ${rule.min}.`);
      }
      if (rule.max !== undefined && value > rule.max) {
        throw new PatchValidationError('OUT_OF_RANGE', `${path} (${value}) exceeds maximum ${rule.max}.`);
      }
      return value;
    }
    case 'double': {
      if (typeof value !== 'number' || !Number.isFinite(value)) {
        throw new PatchValidationError('INVALID_NUMBER_VALUE', `${path} must be a finite number.`);
      }
      if (rule.min !== undefined && value < rule.min) {
        throw new PatchValidationError('OUT_OF_RANGE', `${path} (${value}) is below minimum ${rule.min}.`);
      }
      if (rule.max !== undefined && value > rule.max) {
        throw new PatchValidationError('OUT_OF_RANGE', `${path} (${value}) exceeds maximum ${rule.max}.`);
      }
      return Math.round(value * 10000) / 10000;
    }
    case 'vec3': {
      if (!Array.isArray(value) || value.length !== 3) {
        throw new PatchValidationError('INVALID_VEC3_VALUE', `${path} must be a 3-element number array [r, g, b].`);
      }
      const normalized: number[] = [];
      for (const item of value) {
        if (typeof item !== 'number' || !Number.isFinite(item)) {
          throw new PatchValidationError('INVALID_VEC3_ELEMENT', `${path} entries must be finite numbers.`);
        }
        if (rule.min !== undefined && item < rule.min) {
          throw new PatchValidationError('OUT_OF_RANGE', `${path} channel (${item}) is below minimum ${rule.min}.`);
        }
        if (rule.max !== undefined && item > rule.max) {
          throw new PatchValidationError('OUT_OF_RANGE', `${path} channel (${item}) exceeds maximum ${rule.max}.`);
        }
        normalized.push(Math.round(item * 10000) / 10000);
      }
      return normalized as [number, number, number];
    }
  }
}

function readOldValue(
  currentConfig: Record<string, PrimitivePatchValue> | undefined,
  path: string,
): PrimitivePatchValue | null {
  if (!currentConfig) return null;
  return currentConfig[path] ?? null;
}

function checkCrossFieldConstraints(
  patch: Record<string, PrimitivePatchValue>,
  currentConfig?: Record<string, PrimitivePatchValue>,
): void {
  const airStart =
    (patch['fog.airFogStart'] as number | undefined) ??
    (readOldValue(currentConfig, 'fog.airFogStart') as number | null) ??
    0.9;
  const airEnd =
    (patch['fog.airFogEnd'] as number | undefined) ??
    (readOldValue(currentConfig, 'fog.airFogEnd') as number | null) ??
    1.0;
  if (airStart >= airEnd) {
    throw new PatchValidationError(
      'INVALID_FOG_RANGE',
      `fog.airFogStart (${airStart}) must be less than fog.airFogEnd (${airEnd}).`,
    );
  }

  const weatherStart =
    (patch['fog.weatherFogStart'] as number | undefined) ??
    (readOldValue(currentConfig, 'fog.weatherFogStart') as number | null) ??
    0.99;
  const weatherEnd =
    (patch['fog.weatherFogEnd'] as number | undefined) ??
    (readOldValue(currentConfig, 'fog.weatherFogEnd') as number | null) ??
    1.0;
  if (weatherStart >= weatherEnd) {
    throw new PatchValidationError(
      'INVALID_FOG_RANGE',
      `fog.weatherFogStart (${weatherStart}) must be less than fog.weatherFogEnd (${weatherEnd}).`,
    );
  }
}

export function extractAndValidateAiResponse(
  rawText: string,
  currentConfigSnapshot?: Record<string, PrimitivePatchValue>,
): ValidatedAiPatchResponse {
  if (!rawText || typeof rawText !== 'string') {
    throw new PatchValidationError('EMPTY_AI_RESPONSE', 'Model returned an empty response.');
  }
  if (new TextEncoder().encode(rawText).byteLength > MAX_PATCH_JSON_BYTES * 2) {
    throw new PatchValidationError('RESPONSE_TOO_LARGE', 'AI response exceeded maximum allowed size.');
  }

  let candidate = rawText.trim();
  const fenceMatch = /^```(?:json)?\s*([\s\S]*?)\s*```$/i.exec(candidate);
  if (fenceMatch) {
    candidate = fenceMatch[1].trim();
  } else {
    const firstBrace = candidate.indexOf('{');
    const lastBrace = candidate.lastIndexOf('}');
    if (firstBrace !== -1 && lastBrace > firstBrace) {
      candidate = candidate.slice(firstBrace, lastBrace + 1);
    }
  }

  // Explicitly detect raw JSON keys before JSON.parse so __proto__ cannot slip past Object.keys
  if (/["'](?:__proto__|constructor|prototype)["']\s*:/i.test(candidate)) {
    throw new PatchValidationError('UNSAFE_OBJECT_KEY', 'Forbidden prototype key in AI output.');
  }

  let parsed: unknown;
  try {
    parsed = JSON.parse(candidate);
  } catch {
    throw new PatchValidationError('INVALID_JSON', 'AI response was not valid JSON.');
  }

  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    throw new PatchValidationError('INVALID_SCHEMA', 'AI response root must be a JSON object.');
  }

  assertSafeJsonStructure(parsed);

  const obj = parsed as Record<string, unknown>;
  if (typeof obj.summary !== 'string' || obj.summary.trim().length < 4) {
    throw new PatchValidationError('INVALID_SUMMARY', 'AI response missing a readable summary.');
  }

  if (!obj.patch || typeof obj.patch !== 'object' || Array.isArray(obj.patch)) {
    throw new PatchValidationError('INVALID_PATCH_OBJECT', 'AI response missing "patch" object.');
  }

  const rawPatch = obj.patch as Record<string, unknown>;
  const patchKeys = Object.keys(rawPatch);
  if (patchKeys.length === 0) {
    throw new PatchValidationError('EMPTY_PATCH', 'AI generated zero shader changes.');
  }
  if (patchKeys.length > MAX_PATCH_FIELDS) {
    throw new PatchValidationError(
      'PATCH_TOO_LARGE',
      `Patch contains ${patchKeys.length} fields; maximum is ${MAX_PATCH_FIELDS}.`,
    );
  }

  const encodedPatchSize = new TextEncoder().encode(JSON.stringify(rawPatch)).byteLength;
  if (encodedPatchSize > MAX_PATCH_JSON_BYTES) {
    throw new PatchValidationError('PATCH_BYTES_EXCEEDED', 'Patch size exceeded limit.');
  }

  const seenPaths = new Set<string>();
  const validatedPatch: Record<string, PrimitivePatchValue> = {};
  for (const fieldPath of patchKeys) {
    if (seenPaths.has(fieldPath)) {
      throw new PatchValidationError('DUPLICATE_FIELD', `Duplicate patch path: ${fieldPath}`);
    }
    seenPaths.add(fieldPath);

    const rule = VV_FIELD_ALLOWLIST[fieldPath];
    if (!rule) {
      throw new PatchValidationError(
        'UNSUPPORTED_FIELD',
        `Unsupported shader property "${fieldPath}" is not in the schema allowlist.`,
      );
    }

    validatedPatch[fieldPath] = validateValueAgainstRule(fieldPath, rawPatch[fieldPath], rule);
  }

  checkCrossFieldConstraints(validatedPatch, currentConfigSnapshot);

  // Build reason lookup from optional model-supplied changes array; never trust AI's oldValue
  const reasonByField = new Map<string, string>();
  const seenReasonFields = new Set<string>();
  if (Array.isArray(obj.changes)) {
    for (const item of obj.changes) {
      if (!item || typeof item !== 'object' || Array.isArray(item)) {
        throw new PatchValidationError('INVALID_CHANGE_ITEM', 'Change entries must be objects.');
      }
      const rec = item as Record<string, unknown>;
      const f = typeof rec.field === 'string' ? rec.field.trim() : '';
      if (!f || !VV_FIELD_ALLOWLIST[f]) {
        throw new PatchValidationError(
          'UNSUPPORTED_FIELD',
          `Unsupported change field "${f || '<empty>'}" in changes list.`,
        );
      }
      if (seenReasonFields.has(f)) {
        throw new PatchValidationError('DUPLICATE_CHANGE_PATH', `Duplicate change entry for ${f}`);
      }
      seenReasonFields.add(f);
      if (typeof rec.reason === 'string' && rec.reason.trim().length > 0) {
        reasonByField.set(f, rec.reason.trim().slice(0, 180));
      }
    }
  }

  const changes: AiPatchChangeItem[] = Object.entries(validatedPatch).map(([fieldPath, newVal]) => {
    const rule = VV_FIELD_ALLOWLIST[fieldPath];
    return {
      category: rule.category,
      field: fieldPath,
      oldValue: readOldValue(currentConfigSnapshot, fieldPath),
      newValue: newVal,
      reason: reasonByField.get(fieldPath) ?? `Adjusted ${fieldPath} to match your shader prompt.`,
    };
  });

  const warnings: string[] = Array.isArray(obj.warnings)
    ? obj.warnings
        .filter((w): w is string => typeof w === 'string' && w.trim().length > 0)
        .map((w) => w.trim().slice(0, 160))
        .slice(0, 5)
    : [];

  let performanceImpact: PerformanceImpact = 'low';
  if (obj.performanceImpact === 'medium' || obj.performanceImpact === 'high') {
    performanceImpact = obj.performanceImpact;
  }

  return {
    success: true,
    summary: obj.summary.trim().slice(0, 260),
    changes,
    patch: validatedPatch,
    warnings,
    performanceImpact,
  };
}
