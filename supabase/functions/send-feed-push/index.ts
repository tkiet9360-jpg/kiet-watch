import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import webpush from "npm:web-push@3.6.7";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS"
};
const reply = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply({ error: "Method not allowed" }, 405);
  try {
    const url = Deno.env.get("SUPABASE_URL")!;
    const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const pub = Deno.env.get("VAPID_PUBLIC_KEY")!;
    const priv = Deno.env.get("VAPID_PRIVATE_KEY")!;
    if (!url || !anon || !service || !pub || !priv) throw new Error("Missing server secrets");

    const token = (req.headers.get("Authorization") || "").replace(/^Bearer\\s+/i, "");
    if (!token) return reply({ error: "Unauthorized" }, 401);
    const authClient = createClient(url, anon, { global: { headers: { Authorization: "Bearer " + token } } });
    const { data: { user }, error: authError } = await authClient.auth.getUser(token);
    if (authError || !user) return reply({ error: "Unauthorized" }, 401);

    const body = await req.json();
    const postId = String(body.post_id || "").trim().slice(0, 100);
    if (!postId) return reply({ error: "Missing post_id" }, 400);

    const admin = createClient(url, service);
    const { data: proof, error: proofError } = await admin.from("kw_notifications")
      .select("id,title,body").eq("actor_id", user.id).eq("kind", "feed_post_created")
      .contains("metadata", { post_id: postId }).limit(1);
    if (proofError) throw proofError;
    if (!proof?.length) return reply({ error: "No matching feed-post notification" }, 403);

    const { data: staff, error: roleError } = await admin.from("kw_user_roles")
      .select("user_id").in("role", ["admin", "moderator"]);
    if (roleError) throw roleError;
    const ids = [...new Set((staff || []).map((x) => x.user_id).filter(Boolean).filter((id) => id !== user.id))];
    if (!ids.length) return reply({ sent: 0, reason: "No staff recipients" });

    const { data: subs, error: subError } = await admin.from("kw_push_subscriptions")
      .select("id,user_id,endpoint,p256dh,auth").in("user_id", ids);
    if (subError) throw subError;

    webpush.setVapidDetails("mailto:admin@kiet-watch.app", pub, priv);
    const notification = proof[0];
    const payload = JSON.stringify({
      title: notification.title || "KIỆT WATCH • BÀI VIẾT MỚI",
      body: notification.body || "Có thành viên vừa đăng bài mới.",
      url: "./",
      tag: "feed-post-" + postId
    });
    const results = await Promise.all((subs || []).map(async (sub) => {
      try {
        await webpush.sendNotification(
          { endpoint: sub.endpoint, keys: { p256dh: sub.p256dh, auth: sub.auth } },
          payload
        );
        return true;
      } catch (error) {
        if (error?.statusCode === 404 || error?.statusCode === 410) {
          await admin.from("kw_push_subscriptions").delete().eq("id", sub.id);
        }
        console.error("Feed push send failed", error);
        return false;
      }
    }));
    return reply({ sent: results.filter(Boolean).length, attempted: results.length });
  } catch (error) {
    console.error(error);
    return reply({ error: error?.message || "Feed push failed" }, 500);
  }
});