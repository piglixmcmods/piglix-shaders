export async function verifyTurnstileIfRequired(params: {
  request: Request;
  turnstileToken?: string;
  requiredForWeb: boolean;
  secret?: string;
}): Promise<{ ok: boolean; reason?: string }> {
  if (!params.requiredForWeb) {
    return { ok: true };
  }

  // Only enforce Turnstile on browser-originated requests
  const origin = params.request.headers.get('Origin');
  if (!origin) {
    return { ok: true };
  }

  if (!params.secret) {
    return { ok: false, reason: 'Turnstile verification is required but not configured.' };
  }

  const token = (params.turnstileToken ?? '').trim();
  if (!token) {
    return { ok: false, reason: 'Please complete the human verification check.' };
  }

  const form = new URLSearchParams();
  form.set('secret', params.secret);
  form.set('response', token);
  const ip = params.request.headers.get('CF-Connecting-IP');
  if (ip) form.set('remoteip', ip);

  const res = await fetch('https://challenges.cloudflare.com/turnstile/v0/siteverify', {
    method: 'POST',
    body: form,
  });

  if (!res.ok) {
    return { ok: false, reason: 'Human verification service unavailable.' };
  }

  const data = (await res.json()) as { success?: boolean };
  return data.success === true
    ? { ok: true }
    : { ok: false, reason: 'Human verification failed. Please try again.' };
}
