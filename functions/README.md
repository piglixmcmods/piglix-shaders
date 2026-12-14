# Piglix AI Shader Studio — Free-Tier Cloudflare Backend

Cloudflare Worker + D1 + Workers AI (`@cf/meta/llama-3.3-70b-instruct-fp8-fast`) backend for Piglix AI Shader Studio.

## Architecture Overview
- **Auth**: Verifies Firebase ID Tokens (`RS256`) issued by Firebase project `shader-generator-for-mcpe` using Google's cached JWK keys (`crypto.subtle`, zero paid auth servers).
- **Database**: Cloudflare D1 (`piglix-ai-studio-db`) with SQL migrations in `migrations/0001_ai_shader_studio.sql`.
- **Credits**: Exactly `3` initial free credits per anonymous Firebase UID, atomic reservation & finalization/refund, idempotency protection, stale reservation recovery (>90s), and zero-credit interest form storage (`interest_submissions`).
- **AI**: Cloudflare Workers AI (`env.AI`) with strict JSON schema & `VVShaderConfig` allowlist validation. Optional secondary Gemini Developer API free tier is **disabled by default** (`ENABLE_SECONDARY_GEMINI = "false"`).
- **Quota Safety**: Stops inference automatically below the daily free-tier Workers AI limit (`DAILY_NEURONS_SAFETY_CAP = "8500"`).

## One-Time Deployment Steps (Free Tier)

1. **Enable Firebase Anonymous Sign-In**
   - Open Firebase Console for project `shader-generator-for-mcpe` -> **Authentication -> Sign-in method -> Anonymous -> Enable**.
   - Note: Anonymous UIDs persist across app restarts via Firebase Auth storage, but clearing app data or reinstalling creates a new anonymous UID (experimental limit).

2. **Create & Migrate Cloudflare D1 Database**
   ```bash
   cd functions
   npm install
   npx wrangler login
   npx wrangler d1 create piglix-ai-studio-db
   ```
   Copy the output `database_id` into `functions/wrangler.toml`, then apply migrations:
   ```bash
   npx wrangler d1 migrations apply piglix-ai-studio-db --remote
   ```

3. **Deploy Worker**
   ```bash
   npx wrangler deploy
   ```
   Note your deployed Worker URL (e.g. `https://piglix-ai-shader-studio.<your-subdomain>.workers.dev`).

4. **Point Flutter Build to Worker URL**
   ```bash
   cd ../piglix_shader_builder
   flutter build apk --release --dart-define=AI_BACKEND_URL=https://piglix-ai-shader-studio.<your-subdomain>.workers.dev
   ```

5. *(Optional)* Enable Free-Tier Gemini Secondary Fallback (Disabled by Default)
   Only enable after verifying free-tier quota in Google AI Studio:
   ```bash
   npx wrangler secret put GEMINI_API_KEY
   ```
   And set `ENABLE_SECONDARY_GEMINI = "true"` in `wrangler.toml`.

## Local Tests
```bash
cd functions
npm run typecheck
npm test
```
