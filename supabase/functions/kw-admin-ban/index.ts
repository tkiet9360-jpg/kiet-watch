// Supabase Edge Function: kw-admin-ban
// Deploy with: supabase functions deploy kw-admin-ban
// Configure SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY as Function secrets.
// Never place the service-role key in index.html or any public repository file.
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply(405, { error: "Method not allowed" });
  const url = Deno.env.get("SUPABASE_URL");
  const anon = Deno.env.get("SUPABASE_ANON_KEY");
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !anon || !service) return reply(500, { error: "Missing Function secrets" });
  const authHeader = req.headers.get("Authorization") || "";
  const token = authHeader.replace(/^Bearer\s+/i, "");
  if (!token) return reply(401, { error: "Missing user token" });

  const authClient = createClient(url, anon, { auth: { persistSession: false } });
  const { data: authData, error: authError } = await authClient.auth.getUser(token);
  if (authError || !authData.user) return reply(401, { error: "Invalid user session" });

  const adminClient = createClient(url, service, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: role, error: roleError } = await adminClient
    .from("kw_user_roles").select("role").eq("user_id", authData.user.id).maybeSingle();
  if (roleError || role?.role !== "admin") return reply(403, { error: "Admin role required" });

  let body: { user_id?: string; action?: string; reason?: string };
  try { body = await req.json(); } catch { return reply(400, { error: "Invalid JSON" }); }
  const target = String(body.user_id || "");
  const action = String(body.action || "");
  if (!/^[0-9a-f-]{36}$/i.test(target)) return reply(400, { error: "Invalid user_id" });
  if (target === authData.user.id) return reply(400, { error: "Cannot ban the current admin account" });
  if (action !== "ban" && action !== "unban") return reply(400, { error: "Action must be ban or unban" });

  const { error } = await adminClient.auth.admin.updateUserById(target, {
    ban_duration: action === "ban" ? "876000h" : "none",
  });
  if (error) return reply(400, { error: error.message });
  // Audit is best-effort; the Auth action result remains authoritative.
  try {
    await adminClient.from("kw_admin_audit").insert({
      actor_id: authData.user.id,
      target_user_id: target,
      action: action === "ban" ? "auth_ban_user" : "auth_unban_user",
      details: { reason: String(body.reason || "").slice(0, 300) },
    });
  } catch { /* optional audit table schema may differ */ }
  return reply(200, { ok: true, message: action === "ban" ? "Đã khóa tài khoản Auth." : "Đã mở khóa tài khoản Auth." });
});
