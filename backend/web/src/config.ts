// Deploy-time configuration. Override with Vite env vars for preview deployments.
export const config = {
  gakBase: import.meta.env.VITE_GAK_BASE ?? "https://auth.ganidhu.com",
  syncBase: import.meta.env.VITE_SYNC_BASE ?? "https://YOUR-PROJECT.supabase.co/functions/v1/openusage-sync",
  // Registered as a web OAuth client in GAK; never the device client.
  webClientId: import.meta.env.VITE_GAK_WEB_CLIENT_ID ?? "gak_openusage_web_v1",
};
