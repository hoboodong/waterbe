import { catalog, prepare } from "./actions.ts";
const id = crypto.randomUUID();
const args = {
  store: "mapo",
  department: 1,
  plu: 1,
  expected_price: 2000,
  price: 2500,
  base_content_sha256: "e".repeat(64),
};
const payload = {
  operation_id: id,
  operation: "scale.product.change" as const,
  parameters: args,
};
Deno.test("prepare binds store, operation, id and values; input order is irrelevant", async () => {
  const a = await prepare(payload);
  if (catalog().length !== 6) throw Error("missing operation");
  for (
    const b of [{ ...payload, operation_id: crypto.randomUUID() }, {
      ...payload,
      parameters: { ...args, price: 2501 },
    }, { ...payload, parameters: { ...args, store: "mia" } }]
  ) {
    if ((await prepare(b)).fingerprint === a.fingerprint) {
      throw Error("binding");
    }
  }
  const r = Object.fromEntries(Object.entries(args).reverse());
  if (
    (await prepare({ ...payload, parameters: r })).fingerprint !== a.fingerprint
  ) throw Error("order");
});
Deno.test("invalid writes never prepare", async () => {
  for (
    const bad of [
      { price: 0 },
      { price: args.expected_price },
      { store: "elsewhere" },
      { base_content_sha256: "" },
      { extra: "no" },
    ]
  ) {
    try {
      await prepare({ ...payload, parameters: { ...args, ...bad } });
    } catch {
      continue;
    }
    throw Error("unexpected acceptance");
  }
});
Deno.test("advertising range and empty text", async () => {
  const p = {
    operation_id: id,
    operation: "scale.text.change" as const,
    parameters: {
      store: "mooner",
      text_type: "advertising",
      text_number: 1,
      expected_presence: "missing",
      expected_content: null,
      content: "test",
    },
  };
  await prepare(p);
  for (
    const bad of [{ text_number: 100 }, { content: "  " }, { content: "\0" }, {
      expected_content: "unexpected",
    }]
  ) {
    try {
      await prepare({ ...p, parameters: { ...p.parameters, ...bad } });
    } catch {
      continue;
    }
    throw Error("unexpected acceptance");
  }
});
