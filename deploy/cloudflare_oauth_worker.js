/**
 * Trackly Public OAuth Token Broker (Cloudflare Worker)
 *
 * Keeps your Google OAuth `client_secret` safely on Cloudflare's edge instead
 * of inside downloadable Windows (.exe) or Android (.apk) builds.
 *
 * Environment Variables / Secrets required in Cloudflare:
 *   GOOGLE_CLIENT_ID     (plain text or secret): your Google OAuth Client ID
 *   GOOGLE_CLIENT_SECRET (encrypted secret): your Google OAuth Client Secret
 */
export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if (request.method === 'GET' && url.pathname === '/health') {
      return jsonResponse({ ok: true, service: 'trackly-oauth-broker' }, 200);
    }

    if (request.method !== 'POST' || url.pathname !== '/token') {
      return jsonResponse({ error: 'not_found' }, 404);
    }

    const rawBody = await request.text();
    const params = new URLSearchParams(rawBody);
    const grantType = params.get('grant_type') || '';
    const clientId = params.get('client_id') || '';

    if (!env.GOOGLE_CLIENT_ID || !env.GOOGLE_CLIENT_SECRET) {
      return jsonResponse({ error: 'server_misconfigured' }, 500);
    }

    if (clientId !== env.GOOGLE_CLIENT_ID) {
      return jsonResponse(
        { error: 'unauthorized_client', error_description: 'Client ID mismatch.' },
        403,
      );
    }

    if (grantType !== 'authorization_code' && grantType !== 'refresh_token') {
      return jsonResponse(
        { error: 'unsupported_grant_type' },
        400,
      );
    }

    if (grantType === 'authorization_code') {
      const redirectUri = params.get('redirect_uri') || '';
      if (!redirectUri.startsWith('http://127.0.0.1:')) {
        return jsonResponse(
          { error: 'invalid_request', error_description: 'Invalid loopback redirect URI.' },
          400,
        );
      }
      if (!params.get('code') || !params.get('code_verifier')) {
        return jsonResponse(
          { error: 'invalid_request', error_description: 'Missing PKCE code/verifier.' },
          400,
        );
      }
    }

    params.set('client_secret', env.GOOGLE_CLIENT_SECRET);

    const googleResp = await fetch('https://oauth2.googleapis.com/token', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: params.toString(),
    });

    const respText = await googleResp.text();
    return new Response(respText, {
      status: googleResp.status,
      headers: { 'Content-Type': 'application/json; charset=utf-8' },
    });
  },
};

function jsonResponse(payload, status) {
  return new Response(JSON.stringify(payload), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8' },
  });
}
