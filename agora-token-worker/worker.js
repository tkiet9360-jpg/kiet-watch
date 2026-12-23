const { RtcTokenBuilder, Role } = require("./src/RtcTokenBuilder2");

const APP_ID = "c1a3c33388c14ecc9d9db3cd25562604";
const SUPABASE_URL = "https://mdbnbgxxxglzbfpgttrv.supabase.co";
const SUPABASE_ANON_KEY = "sb_publishable_yxUfYEmeMb3sZAvXLvRLXQ_eqK-XDCP";
const ALLOWED_ORIGIN = "https://tkiet9360-jpg.github.io";
const CHANNEL = "kietwatch";
const TOKEN_TTL_SECONDS = 3600;

function json(data, status, origin) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
      "Access-Control-Allow-Origin": origin || ALLOWED_ORIGIN,
      "Access-Control-Allow-Methods": "POST, OPTIONS",
      "Access-Control-Allow-Headers": "Authorization, Content-Type",
      "Vary": "Origin"
    }
  });
}

async function uidFromSupabaseId(id) {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(id));
  const view = new DataView(digest);
  return (view.getUint32(0, false) & 0x7fffffff) || 1;
}

module.exports = {
  async fetch(request, env) {
    const origin = request.headers.get("Origin") || "";
    if (origin !== ALLOWED_ORIGIN) {
      return new Response("Forbidden origin", { status: 403 });
    }

    if (request.method === "OPTIONS") {
      return new Response(null, {
        status: 204,
        headers: {
          "Access-Control-Allow-Origin": ALLOWED_ORIGIN,
          "Access-Control-Allow-Methods": "POST, OPTIONS",
          "Access-Control-Allow-Headers": "Authorization, Content-Type",
          "Access-Control-Max-Age": "86400",
          "Vary": "Origin"
        }
      });
    }

    const url = new URL(request.url);
    if (url.pathname !== "/rtc-token") return json({ ok: false, error: "Not found" }, 404, origin);
    if (request.method !== "POST") return json({ ok: false, error: "Method not allowed" }, 405, origin);

    const authorization = request.headers.get("Authorization") || "";
    if (!authorization.startsWith("Bearer ")) {
      return json({ ok: false, error: "Missing Supabase session" }, 401, origin);
    }

    try {
      const authResponse = await fetch(SUPABASE_URL + "/auth/v1/user", {
        headers: {
          "apikey": SUPABASE_ANON_KEY,
          "Authorization": authorization
        }
      });
      if (!authResponse.ok) return json({ ok: false, error: "Invalid or expired session" }, 401, origin);
      const user = await authResponse.json();
      if (!user || typeof user.id !== "string") {
        return json({ ok: false, error: "Unable to verify account" }, 401, origin);
      }

      if (!env.AGORA_APP_CERTIFICATE) {
        return json({ ok: false, error: "Agora server secret is not configured" }, 500, origin);
      }

      const uid = await uidFromSupabaseId(user.id);
      const token = RtcTokenBuilder.buildTokenWithUid(
        APP_ID,
        env.AGORA_APP_CERTIFICATE,
        CHANNEL,
        uid,
        Role.PUBLISHER,
        TOKEN_TTL_SECONDS,
        TOKEN_TTL_SECONDS
      );
      if (!token) return json({ ok: false, error: "Token generation failed" }, 500, origin);

      return json({
        ok: true,
        appId: APP_ID,
        channel: CHANNEL,
        uid,
        token,
        expiresIn: TOKEN_TTL_SECONDS
      }, 200, origin);
    } catch (error) {
      return json({ ok: false, error: "Token service error" }, 500, origin);
    }
  }
};
