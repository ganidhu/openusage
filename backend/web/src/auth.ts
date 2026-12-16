import { config } from "./config";

// GAK OAuth 2.1 / OIDC sign-in with authorization code + S256 PKCE, entirely client-side.
// Tokens stay in sessionStorage so a new tab signs in fresh; nothing secret is ever stored here
// because this is a public client.

const TOKEN_KEY = "tokencentral.web.token";
const STATE_KEY = "tokencentral.web.pkce";

export type Session = { accessToken: string; scope: string; name?: string; email?: string };

function base64url(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function randomString(length: number): string {
  const bytes = new Uint8Array(length);
  crypto.getRandomValues(bytes);
  return base64url(bytes);
}

export function currentSession(): Session | null {
  try {
    const raw = sessionStorage.getItem(TOKEN_KEY);
    return raw ? JSON.parse(raw) : null;
  } catch {
    return null;
  }
}

export function signOut() {
  sessionStorage.removeItem(TOKEN_KEY);
  sessionStorage.removeItem(STATE_KEY);
}

export async function beginSignIn() {
  const discovery = await fetch(`${config.gakBase}/api/auth/.well-known/openid-configuration`).then((r) => r.json());
  const verifier = randomString(48);
  const state = randomString(24);
  const challenge = base64url(new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(verifier))));
  sessionStorage.setItem(STATE_KEY, JSON.stringify({ verifier, state, authorizationEndpoint: discovery.authorization_endpoint }));

  const params = new URLSearchParams({
    response_type: "code",
    client_id: config.webClientId,
    redirect_uri: window.location.origin + "/",
    scope: "openid profile email",
    state,
    code_challenge: challenge,
    code_challenge_method: "S256",
  });
  window.location.assign(`${discovery.authorization_endpoint}?${params}`);
}

// Handles the ?code= redirect. Returns the session when this load is a callback, null otherwise.
export async function completeSignIn(): Promise<Session | null> {
  const params = new URLSearchParams(window.location.search);
  const code = params.get("code");
  if (!code) return null;
  const stored = sessionStorage.getItem(STATE_KEY);
  if (!stored) throw new Error("Sign-in state is missing. Try signing in again.");
  const { verifier, state } = JSON.parse(stored);
  if (params.get("state") !== state) throw new Error("Sign-in state mismatch. Try signing in again.");

  const discovery = await fetch(`${config.gakBase}/api/auth/.well-known/openid-configuration`).then((r) => r.json());
  const response = await fetch(discovery.token_endpoint, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "authorization_code",
      client_id: config.webClientId,
      code,
      redirect_uri: window.location.origin + "/",
      code_verifier: verifier,
    }),
  });
  const payload = await response.json();
  if (!response.ok) throw new Error(payload?.error_description ?? payload?.error ?? "Sign-in failed.");
  const session: Session = { accessToken: payload.access_token, scope: payload.scope ?? "" };
  // OIDC sign-in carries the profile in the id token; it is display-only identity here,
  // decoded without verification because it just arrived over TLS from the issuer itself.
  if (typeof payload.id_token === "string") {
    try {
      const claims = JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(payload.id_token.split(".")[1].replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0))));
      if (typeof claims.name === "string") session.name = claims.name;
      if (typeof claims.email === "string") session.email = claims.email;
    } catch {
      // A session without display identity still works; the menu just shows less.
    }
  }
  sessionStorage.setItem(TOKEN_KEY, JSON.stringify(session));
  sessionStorage.removeItem(STATE_KEY);
  window.history.replaceState({}, "", window.location.pathname);
  return session;
}
