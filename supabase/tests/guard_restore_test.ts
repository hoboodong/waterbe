import {
  type Anchor,
  extract,
  hash,
  recover,
  stores,
  streams,
} from "../functions/waterbe-guard/restore.ts";

const bytes = (s: string) => new TextEncoder().encode(s);
const assert = (v: unknown) => {
  if (!v) throw Error("test assertion");
};
async function rejects(f: () => Promise<unknown>) {
  try {
    await f();
  } catch {
    return;
  }
  throw Error("invalid input accepted");
}
async function gzip(b: Uint8Array) {
  const stream = new Blob([new Uint8Array(b)]).stream().pipeThrough(
    new CompressionStream("gzip"),
  );
  return new Uint8Array(await new Response(stream).arrayBuffer());
}
async function pack(name: string) {
  const row = ["history", "baseline"].includes(name)
    ? { sequence: 5, body: { ok: true }, received_at: "now" }
    : {
      source: { file_id: "example", row_count: 1 },
      rows: [{ source_file_id: "example" }],
    };
  const content = bytes(
    JSON.stringify({
      format: "waterbe-ops-v1",
      stream: name,
      items: 1,
      rows: [row],
    }),
  );
  const blob = await gzip(content);
  const anchor = {
    source: name,
    file_id: "unused",
    digest: await hash(blob),
    content_sha: await hash(content),
    items: 1,
    seq: "",
    parent: "",
  };
  return { anchor, blob };
}
async function page(name: string) {
  const parent = "a".repeat(64);
  const part = await gzip(
    bytes(
      JSON.stringify({
        version: 1,
        pi: stores[name],
        parent,
        before: { X: 0 },
        items: { X: [1] },
        after: { X: 1 },
      }),
    ),
  );
  const digest = await hash(part);
  const header = bytes(
    JSON.stringify({
      version: 1,
      pages: [{ store_id: name, seq: 17, bytes: part.length, parent, digest }],
    }) + "\n",
  );
  const blob = new Uint8Array([...header, ...part]);
  const anchor = {
    source: name,
    file_id: "unused",
    digest: await hash(blob),
    content_sha: digest,
    items: 1,
    seq: "17",
    parent,
  };
  return { anchor, blob };
}
Deno.test("rebuild and reopen all nine sources in a temporary directory", async () => {
  const samples = await Promise.all([
    ...streams.map(pack),
    ...Object.keys(stores).map(page),
  ]);
  const anchors: Anchor[] = samples.map((x) => x.anchor);
  const counts = await recover(
    anchors,
    async (a) => samples.find((x) => x.anchor === a)!.blob,
  );
  assert(
    Object.keys(counts).length === 9 &&
      Object.values(counts).every((n) => n === 1),
  );
  await rejects(() => recover(anchors.slice(1), async () => new Uint8Array()));
});
Deno.test("do not accept a corrupt pack, incomplete sale, wrong parent, page or store", async () => {
  const { anchor, blob } = await pack("daeyoung");
  await rejects(() => extract({ ...anchor, items: 2 }, blob));
  await rejects(() => extract({ ...anchor, content_sha: "00" }, blob));
  await rejects(() => extract(anchor, blob.slice(0, -1)));
  const p = await page("mia");
  for (
    const change of [{ parent: "wrong" }, { seq: "18" }, { source: "wolgye" }, {
      content_sha: "bad",
    }]
  ) {
    await rejects(() => extract({ ...p.anchor, ...change }, p.blob));
  }
});
