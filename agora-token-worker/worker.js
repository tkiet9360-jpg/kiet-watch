import { RtcTokenBuilder, Role } from "./src/RtcTokenBuilder2.js";

const APP_ID = "c1a3c33388c14ecc9d9db3cd25562604";
const SUPABASE_URL = "https://mdbnbgxxxglzbfpgttrv.supabase.co";
const SUPABASE_ANON_KEY = "sb_publishable_yxUfYEmeMb3sZAvXLvRLXQ_eqK-XDCP";
const ALLOWED_ORIGIN = "https://tkiet9360-jpg.github.io";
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

export default {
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
      const body = await request.json();
      const roomCode = typeof body?.roomCode === "string" ? body.roomCode.trim().toUpperCase() : "";
      if (!/^[A-Z0-9]{4,12}$/.test(roomCode)) {
        return json({ ok: false, error: "Mã phòng không hợp lệ (4–12 ký tự A-Z hoặc 0-9)." }, 400, origin);
      }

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

      // Verify membership using the existing SECURITY DEFINER room heartbeat RPC.
      const membershipResponse = await fetch(SUPABASE_URL + "/rest/v1/rpc/kw_room_touch", {
        method: "POST",
        headers: {
          "apikey": SUPABASE_ANON_KEY,
          "Authorization": authorization,
          "Content-Type": "application/json"
        },
        body: JSON.stringify({ p_code: roomCode })
      });
      if (!membershipResponse.ok) {
        return json({ ok: false, error: "Không xác minh được quyền tham gia phòng." }, 403, origin);
      }
      const isMember = await membershipResponse.json();
      if (isMember !== true) {
        return json({ ok: false, error: "Tài khoản chưa tham gia phòng này hoặc phòng đã đóng." }, 403, origin);
      }

      if (!env.AGORA_APP_CERTIFICATE) {
        return json({ ok: false, error: "Agora server secret is not configured" }, 500, origin);
      }

      const channel = "kiet-watch-" + roomCode;
      const uid = await uidFromSupabaseId(user.id);
      const token = RtcTokenBuilder.buildTokenWithUid(
        APP_ID,
        env.AGORA_APP_CERTIFICATE,
        channel,
        uid,
        Role.PUBLISHER,
        TOKEN_TTL_SECONDS,
        TOKEN_TTL_SECONDS
      );
      if (!token) return json({ ok: false, error: "Token generation failed" }, 500, origin);

      return json({
        ok: true,
        appId: APP_ID,
        channel,
        uid,
        token,
        expiresIn: TOKEN_TTL_SECONDS
      }, 200, origin);
    } catch (error) {
      return json({ ok: false, error: "Token service error" }, 500, origin);
    }
  }
};
