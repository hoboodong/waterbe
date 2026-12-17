// The selection is made by the server from completed, mirrored records only.
export const stores: Record<string, string> = {
  mapo: "mapo2",
  mia: "mia2",
  mooner: "mooner2",
  wangsimni: "wangsim2",
  wolgye: "wolgye2",
};
export const streams = ["baseline", "history", "namseon", "daeyoung"];
export type Anchor = {
  source: string;
  file_id: string;
  digest: string;
  content_sha: string;
  items: number;
  seq: string;
  parent: string;
};
export function need(ok: unknown): asserts ok {
  if (!ok) throw new Error("invalid evidence");
}
const decode = (b: Uint8Array) =>
  new TextDecoder("utf-8", { fatal: true }).decode(b);
const encode = (s: string) => new TextEncoder().encode(s);
export async function hash(b: Uint8Array) {
  return Array.from(
    new Uint8Array(await crypto.subtle.digest("SHA-256", new Uint8Array(b))),
    (n) => n.toString(16).padStart(2, "0"),
  ).join("");
}
async function bounded(
  stream: ReadableStream<Uint8Array>,
  max = 12 * 1024 * 1024,
) {
  let size = 0;
  const chunks: Uint8Array[] = [];
  for await (const part of stream) {
    size += part.length;
    need(size <= max);
    chunks.push(part);
  }
  const result = new Uint8Array(size);
  let offset = 0;
  for (const part of chunks) {
    result.set(part, offset);
    offset += part.length;
  }
  return result;
}
async function unzip(b: Uint8Array) {
  return await bounded(
    new Blob([new Uint8Array(b)]).stream().pipeThrough(
      new DecompressionStream("gzip"),
    ),
  );
}
function objectKeys(o: object) {
  return JSON.stringify(Object.keys(o).sort());
}
export async function extract(
  a: Anchor,
  bytes: Uint8Array,
  step: (v: string) => void = () => {},
) {
  step("file_hash");
  need(await hash(bytes) === a.digest);
  if (streams.includes(a.source)) {
    step("unzip");
    const raw = await unzip(bytes);
    need(await hash(raw) === a.content_sha);
    step("pack");
    const m = JSON.parse(decode(raw));
    need(
      m.format === "waterbe-ops-v1" && m.stream === a.source &&
        Array.isArray(m.rows) &&
        m.items === a.items && m.items === m.rows.length && m.items > 0,
    );
    step("record");
    const keys = new Set<string>();
    for (const row of m.rows) {
      let key: string;
      if (a.source === "baseline" || a.source === "history") {
        need("body" in row && row.received_at && row.sequence != null);
        key = String(row.sequence);
      } else {
        const s = row.source;
        key = s.file_id;
        need(
          key && Array.isArray(row.rows) && s.row_count === row.rows.length &&
            row.rows.every((x: { source_file_id: string }) =>
              x.source_file_id === key
            ),
        );
      }
      need(!keys.has(key));
      keys.add(key);
    }
    return m.rows;
  }
  need(Object.hasOwn(stores, a.source));
  step("manifest");
  let offset = bytes.indexOf(10) + 1;
  need(offset > 1);
  const manifest = JSON.parse(decode(bytes.subarray(0, offset - 1)));
  need(manifest.version === 1 && Array.isArray(manifest.pages));
  const selected = [];
  for (const entry of manifest.pages) {
    need(
      Number.isSafeInteger(entry.bytes) && entry.bytes > 0 &&
        offset + entry.bytes <= bytes.length,
    );
    step("page");
    const page = bytes.subarray(offset, offset + entry.bytes);
    offset += entry.bytes;
    need(await hash(page) === entry.digest);
    if (entry.store_id !== a.source || String(entry.seq) !== a.seq) continue;
    step("anchor");
    need(entry.digest === a.content_sha && entry.parent === a.parent);
    step("decompress");
    const row = JSON.parse(decode(await unzip(page)));
    step("fields");
    need(
      row.version === 1 && row.pi === stores[a.source] &&
        row.parent === a.parent &&
        objectKeys(row.before) === objectKeys(row.items) &&
        objectKeys(row.after) === objectKeys(row.items),
    );
    selected.push(row);
  }
  step("selection");
  need(offset === bytes.length && selected.length === 1);
  return selected;
}

// A separate ephemeral directory for each drill. Re-open, parse and compare every record.
export async function recover(
  anchors: Anchor[],
  download: (a: Anchor) => Promise<Uint8Array>,
  step: (v: string) => void = () => {},
) {
  need(
    JSON.stringify(anchors.map((a) => a.source).sort()) ===
      JSON.stringify([...streams, ...Object.keys(stores)].sort()),
  );
  const dir = await Deno.makeTempDir({ prefix: "verify-" });
  const counts: Record<string, number> = {};
  try {
    for (const a of anchors) {
      const rows = await extract(a, await download(a), step);
      step("write");
      const path = dir + "/" + a.source + ".jsonl";
      const lines = rows.map((row: unknown) => JSON.stringify(row));
      await Deno.writeFile(path, encode(lines.join("\n")), {
        createNew: true,
      });
      step("reopen");
      const restored = decode(await Deno.readFile(path)).split("\n");
      need(restored.length === lines.length);
      for (let i = 0; i < lines.length; i++) {
        need(JSON.stringify(JSON.parse(restored[i])) === lines[i]);
      }
      counts[a.source] = restored.length;
    }
    return counts;
  } finally {
    await Deno.remove(dir, { recursive: true });
  }
}

export async function drive(route: Record<string, string>) {
  need(route.scope === "https://www.googleapis.com/auth/drive.file");
  const grant = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    redirect: "error",
    signal: AbortSignal.timeout(10000),
    body: new URLSearchParams({
      client_id: route.client_id,
      client_secret: route.client_secret,
      refresh_token: route.refresh_token,
      grant_type: "refresh_token",
    }),
  });
  need(grant.ok);
  const auth = await grant.json();
  need(auth.scope === route.scope && auth.access_token);
  let cached = "", previous: Uint8Array = new Uint8Array();
  return async (a: Anchor) => {
    need(/^[a-zA-Z0-9_-]+$/.test(a.file_id));
    if (cached !== a.file_id) {
      const response = await fetch(
        "https://www.googleapis.com/drive/v3/files/" + a.file_id + "?alt=media",
        {
          headers: { Authorization: "Bearer " + auth.access_token },
          signal: AbortSignal.timeout(12000),
          redirect: "error",
        },
      );
      need(response.ok && response.body);
      previous = await bounded(response.body);
      cached = a.file_id;
    }
    return previous;
  };
}
