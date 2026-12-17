import { createRemoteJWKSet, jwtVerify } from "npm:jose@6.3.1";
import postgres from "npm:postgres@3.4.9";
import { type Anchor, drive, hash, need, recover } from "./restore.ts";
const db = postgres(Deno.env.get("SUPABASE_DB_URL")!, {
  prepare: false,
  max: 2,
  idle_timeout: 5,
  connect_timeout: 6,
});
const issuer = "https://token.actions.githubusercontent.com";
const keys = createRemoteJWKSet(new URL(issuer + "/.well-known/jwks"));
const projects: Record<string, string> = {
  waterbe: "1171609055",
  cascl5200: "1282197716",
  seacode_new: "1212378519",
};

async function report(req: Request, token: string) {
  try {
    need(Number(req.headers.get("content-length") ?? 9999) <= 512);
    const body = await req.text();
    const audience = "waterbe-check-v1-" +
      await hash(new TextEncoder().encode(body));
    const { payload: p } = await jwtVerify(token, keys, {
      issuer,
      audience,
      algorithms: ["RS256"],
      maxTokenAge: 300,
    });
    const repo = String(p.repository), name = repo.split("/")[1];
    need(
      Object.hasOwn(projects, name) && repo === "hoboodong/" + name &&
        p.repository_id === projects[name] &&
        p.repository_owner_id === "218219138" && p.ref === "refs/heads/main" &&
        p.workflow_ref ===
          repo + "/.github/workflows/compatibility.yml@refs/heads/main" &&
        p.runner_environment === "github-hosted" &&
        ["push", "schedule", "workflow_dispatch"].includes(
          String(p.event_name),
        ) &&
        /^[0-9a-f]{40}$/.test(String(p.sha)),
    );
    const { fingerprint, passed } = JSON.parse(body);
    need(typeof passed === "boolean" && /^[0-9a-f]{64}$/.test(fingerprint));
    const [row] = await db`select waterbe_guard.report(${name},${
      String(p.sha)
    },${fingerprint},
      ${Number(p.run_number)},${Number(p.run_attempt)},${passed}) as matched`;
    return Response.json({ matched: row.matched }, {
      status: row.matched ? 200 : 409,
    });
  } catch {
    return new Response(null, { status: 403 });
  }
}

async function drill(token: string) {
  if (!/^[0-9a-f-]{36}$/.test(token)) {
    return new Response(null, { status: 403 });
  }
  const [job] =
    await db`update waterbe_guard.drills set started=now(),phase='running',nonce_hash=null
   where nonce_hash=sha256(convert_to(${token}::text,'UTF8')) and started is null
   and requested>now()-interval '2 minutes' returning id`;
  if (!job) return new Response(null, { status: 403 });
  let phase = "manifest";
  try {
    const rows = await db<Anchor[]>`
    with packs as (
      select distinct on(stream) stream as source,file_id,digest,content_sha,items::int,
        null::text as seq,parent from waterbe_ops.packs where state='done' order by stream,id desc
    ), stores as (
      select distinct on(a.store_id) a.store_id as source,m.file_id,m.bundle_hash as digest,
        a.digest as content_sha,1 as items,a.seq::text as seq,a.parent
      from caspi_link.archives a join caspi_link.mirror m using(digest)
      where m.file_id is not null and m.bundle_hash is not null order by a.store_id,a.seq desc
    ) select * from packs union all select * from stores order by file_id`;
    need(rows.length === 9);
    phase = "drive";
    const [credential] =
      await db`select decrypted_secret::jsonb as config from vault.decrypted_secrets
      where name='waterbe_store_drive'`;
    const download = await drive(credential.config);
    phase = "recovery";
    const counts = await recover(rows, async (a) => {
      phase = "download_" + a.source;
      const bytes = await download(a);
      phase = "restore_" + a.source;
      return bytes;
    }, (code) => {
      phase = phase.split(":")[0] + ":" + code;
    });
    phase = "complete";
    await db`update waterbe_guard.drills set passed=true,finished=now(),phase='complete',
       counts=${db.json(counts)} where id=${job.id} and passed is null`;
    return new Response(null, { status: 204 });
  } catch (e) {
    if (e instanceof Error) {
      phase += ":" +
        ([
            "Error",
            "TypeError",
            "NotSupported",
            "PermissionDenied",
            "NotFound",
            "SyntaxError",
            "RangeError",
          ].includes(e.name)
          ? e.name
          : "other");
    }
    await db`update waterbe_guard.drills set passed=false,finished=now(),phase=${phase}
      where id=${job.id} and passed is null`;
    return new Response(null, { status: 500 });
  }
}
Deno.serve(async (req) => {
  try {
    const token = req.headers.get("authorization")?.match(/^Bearer (\S+)$/)
      ?.[1];
    if (!token || req.method !== "POST") {
      return new Response(null, { status: 403 });
    }
    const path = new URL(req.url).pathname;
    if (path.endsWith("/ci")) return await report(req, token);
    if (path.endsWith("/restore")) return await drill(token);
    return new Response(null, { status: 404 });
  } catch {
    return new Response(null, { status: 503 });
  }
});
