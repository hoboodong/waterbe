"""Opt-in, live read-only MCP verification. Only output counts, never raw records."""

import asyncio
import os
import sys
import uuid
from datetime import date, timedelta

import httpx2
import waterbe_cloud as client
from mcp import ClientSession
from mcp.client.stdio import StdioServerParameters, stdio_client


def check(ok, message):
    if not ok:
        raise RuntimeError(message)


async def test_remote():
    async with httpx2.AsyncClient(timeout=35) as http:
        for headers, status in [
            ({}, 401),
            ({"Authorization": "Bearer " + "0" * 64}, 401),
            ({"Origin": "https://example.org"}, 403),
        ]:
            response = await http.post(client.URL, headers=headers, json={})
            check(response.status_code == status, f"auth failed {response.status_code}")
    print("Authentication checks passed")
    day = (date.today() - timedelta(days=1)).isoformat()
    cases = {
        "system.check": {},
        "backup.status": {},
        "history.status": {},
        "history.read": {
            "business_date": day,
            "store": "mapo",
            "feature": "caspi.cloud.scheduled",
            "limit": 1,
        },
        "products.read": {"store": "mapo", "name": "김", "limit": 1},
        "scale.products.read": {"store": "mapo", "department": 1, "plu": 1},
        "scale.texts.read": {"store": "mapo", "text_number": 1},
        "scale.work.read": {"store": "mapo", "limit": 1},
        "scale.operation.read": {"operation_id": str(uuid.uuid4())},
        "scale.collection.status": {"store": "mapo", "limit": 1},
        "sales.namseon.read": {"business_date": day},
        "sales.daeyoung.read": {"business_date": day},
    }
    errors = []
    async with client.connect() as session:
        start = await client.invoke(session, "waterbe_start", {})
        listed = await client.invoke(session, "waterbe_list_operations", {})
        check(
            set(cases) == set(start["operations"]) == {o["operation"] for o in listed},
            "catalog",
        )
        check(
            {item["operation"] for item in start["actions"]}
            == {
                "scale.products.refresh",
                "scale.texts.refresh",
                "scale.day.read",
                "scale.collect",
                "scale.product.change",
                "scale.text.change",
            },
            "action catalog",
        )
        item = {
            "operation_id": str(uuid.uuid4()),
            "operation": "scale.collect",
            "parameters": {"store": "mapo"},
        }
        preview = await client.invoke(session, "waterbe_prepare_action", item)
        check(
            len(preview["fingerprint"]) == 64
            and preview["parameters"] == item["parameters"],
            "preview",
        )
        current = await client.invoke(
            session, "waterbe_action_status", {"operation_id": item["operation_id"]}
        )
        check(current.get("state") == "unknown", "preview created work")
        for op, params in cases.items():
            try:
                result = await client.invoke(
                    session, "waterbe_call", {"operation": op, "parameters": params}
                )
                data = result["data"]
                check(result["operation"] == op and result["source"] == "supabase", op)
                print(op, result["status"], len(data))
                if op == "system.check":
                    check(
                        {r["store_id"] for r in data}
                        == {"mapo", "mia", "mooner", "wangsimni", "wolgye"},
                        op,
                    )
                if op == "backup.status":
                    check(len(data["streams"]) == 4 and len(data["archives"]) == 5, op)
                    print(
                        "backup",
                        data["checked_at"],
                        "pending",
                        sum(a["pending"] for a in data["archives"]),
                        "gaps",
                        sum(a["gaps"] for a in data["archives"] + data["streams"]),
                        "sales pending",
                        data["unmirrored_sales_sources"],
                    )
            except (KeyError, RuntimeError, ValueError):
                errors.append(op)
        for op, params in [
            ("system.check", {"sql": "invalid"}),
            ("scale.work.read", {"store": "invalid"}),
            (
                "history.read",
                {
                    "business_date": "2026-02-30",
                    "store": None,
                    "feature": "caspi.cloud.drive",
                },
            ),
            ("unsupported", {}),
        ]:
            res = await session.call_tool(
                "waterbe_call", {"operation": op, "parameters": params}
            )
            check(res.is_error, "invalid input accepted")
    check(not errors, str(errors))
    print("Remote MCP checks passed")


async def test_stdio():
    params = StdioServerParameters(
        command=sys.executable,
        args=[client.__file__, "stdio"],
        env={
            k: v
            for k, v in os.environ.items()
            if k.lower()
            in (
                "http_proxy",
                "https_proxy",
                "no_proxy",
                "ssl_cert_file",
                "path",
                "home",
            )
        },
    )
    async with (
        stdio_client(params) as (reader, writer),
        ClientSession(reader, writer) as session,
    ):
        await session.initialize()
        names = {t.name for t in (await session.list_tools()).tools}
        check(
            names
            == {
                "waterbe_start",
                "waterbe_list_operations",
                "waterbe_call",
                "waterbe_find_guides",
                "waterbe_read_guide",
                "waterbe_prepare_action",
                "waterbe_submit_action",
                "waterbe_action_status",
            },
            "unexpected tool list",
        )
        for name, args in [
            ("waterbe_start", {}),
            ("waterbe_list_operations", {}),
            ("waterbe_find_guides", {"query": "MCP"}),
            ("waterbe_read_guide", {"path": "WATERBE_GUIDE.md", "max_lines": 1}),
            ("waterbe_call", {"operation": "backup.status"}),
        ]:
            check(not (await session.call_tool(name, args)).is_error, name)
    print("stdio MCP checks passed")


if __name__ == "__main__":
    asyncio.run(test_stdio() if "--stdio" in sys.argv else test_remote())
