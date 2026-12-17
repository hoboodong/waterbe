import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { z } from "zod";
import type postgres from "postgres";

const store = z.enum(["mapo", "mia", "mooner", "wangsimni", "wolgye"]);
const text_type = z.enum(["advertising", "ingredient"]);
const text = z.string().min(1).max(1000).regex(
  // deno-lint-ignore no-control-regex -- reject control bytes except tab and newlines
  /^[^\x00-\x08\x0b\x0c\x0e-\x1f\x7f]+$/u,
);
const price = z.number().int().positive().max(9999999);
const actions = {
  "scale.collect": z.strictObject({ store }),
  "scale.day.read": z.strictObject({
    store,
    business_date: z.iso.date().regex(/^20/),
    offset: z.number().int().min(0).max(100000).default(0),
    limit: z.number().int().min(1).max(100).default(30),
  }),
  "scale.products.refresh": z.strictObject({ store }),
  "scale.texts.refresh": z.strictObject({ store, text_type }),
  "scale.product.change": z.strictObject({
    store,
    department: z.number().int().min(0).max(99),
    plu: z.number().int().min(1).max(999999),
    base_content_sha256: z.string().regex(/^[a-f0-9]{64}$/),
    expected_price: price,
    price,
  }).refine((a) => a.price !== a.expected_price),
  "scale.text.change": z.strictObject({
    store,
    text_type,
    text_number: z.number().int().min(1).max(1000),
    expected_presence: z.enum(["value", "empty", "missing"]),
    expected_content: text.nullable(),
    content: text,
  }).refine(
    (a) =>
      (a.text_type === "ingredient" || a.text_number <= 99) &&
      (a.expected_presence === "value") === (a.expected_content !== null) &&
      a.content !== a.expected_content && a.content.trim().length > 0,
  ),
};
type Action = keyof typeof actions;
type Params = {
  operation: Action;
  operation_id: string;
  parameters: Record<string, unknown>;
};
const names = Object.keys(actions) as [Action, ...Action[]];
const inputs = {
  operation_id: z.uuid(),
  operation: z.enum(names),
  parameters: z.record(z.string(), z.unknown()),
};
const respond = (value: object, isError = false) => ({
  isError,
  content: [{ type: "text" as const, text: JSON.stringify(value) }],
});
export const catalog = () =>
  names.map((operation) => ({
    operation,
    parameters: z.toJSONSchema(actions[operation]),
  }));
export async function prepare(p: Params) {
  const parameters = actions[p.operation].parse(p.parameters);
  const payload = {
    operation_id: p.operation_id,
    operation: p.operation,
    parameters,
  };
  const bytes = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(JSON.stringify(payload)),
  );
  const fingerprint = Array.from(
    new Uint8Array(bytes),
    (x) => x.toString(16).padStart(2, "0"),
  ).join("");
  return { ...payload, fingerprint };
}
export function registerActions(
  mcp: McpServer,
  db: postgres.Sql,
  client: string,
) {
  mcp.registerTool("waterbe_prepare_action", {
    description: "매장 작업 입력 검증 및 승인용 요약. 요청을 발행하지 않음.",
    annotations: { readOnlyHint: true },
    inputSchema: inputs,
  }, async (p: Params) => {
    try {
      return respond(await prepare(p));
    } catch {
      return respond({ error: "invalid_parameters" }, true);
    }
  });
  mcp.registerTool("waterbe_submit_action", {
    description:
      "관리자가 해당 매장·작업·내용을 별도로 승인한 경우에만 기존 현장 대기열로 전달. 접수 후 같은 ID로 결과 확인.",
    annotations: {
      readOnlyHint: false,
      destructiveHint: true,
      idempotentHint: true,
      openWorldHint: true,
    },
    inputSchema: inputs,
  }, async (p: Params) => {
    let a;
    try {
      a = await prepare(p);
    } catch {
      return respond({ error: "invalid_parameters" }, true);
    }
    try {
      const state = await db.begin(async (sql) => {
        await sql`set local statement_timeout='5s'`;
        await sql`set local lock_timeout='1500ms'`;
        const [r] =
          await sql`select waterbe_mcp.dispatch(${a.operation_id}::uuid,${client},${a.fingerprint},${a.operation},${
            sql.json(a.parameters)
          }::jsonb) state`;
        return r.state;
      });
      return respond(
        { operation_id: p.operation_id, state },
        !["submitted", "already_submitted"].includes(state),
      );
    } catch {
      return respond({
        operation_id: p.operation_id,
        state: "execution_unknown",
        next: "waterbe_action_status",
      }, true);
    }
  });
  mcp.registerTool("waterbe_action_status", {
    description: "허가 및 매장 원 작업 상태와 검증 결과 조회. 재실행 없음.",
    annotations: { readOnlyHint: true },
    inputSchema: { operation_id: z.uuid() },
  }, async ({ operation_id }: { operation_id: string }) => {
    try {
      const [r] =
        await db`select waterbe_mcp.action_status(${operation_id}::uuid,${client}) as info`;
      return respond(r.info);
    } catch {
      return respond({ error: "unavailable" }, true);
    }
  });
}
