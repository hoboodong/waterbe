"""Cloud MCP client and stdio adapter. No SSH, store credentials or admin key."""

from __future__ import annotations

import argparse
import asyncio
import hashlib
import json
import os
import re
import secrets
import stat
import sys
import uuid
from contextlib import asynccontextmanager
from pathlib import Path

import httpx2
from mcp import ClientSession
from mcp.client.streamable_http import streamable_http_client

ROOT = Path(__file__).resolve().parents[2]
KEY = ROOT.parent / ".waterbe-mcp" / "client"
URL = "https://uvlmxspvgaagqaisdvhj.supabase.co/functions/v1/waterbe-mcp"


def credential(create=False):
    if create:
        KEY.parent.mkdir(mode=0o700, exist_ok=True)
    folder = KEY.parent.lstat()
    if (
        not stat.S_ISDIR(folder.st_mode)
        or folder.st_uid != os.getuid()
        or folder.st_mode & 0o077
    ):
        raise PermissionError("Unsafe client folder")
    if create and not KEY.exists():
        with os.fdopen(
            os.open(KEY, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600), "w"
        ) as f:
            f.write(secrets.token_hex(32))
    info = KEY.lstat()
    if (
        not stat.S_ISREG(info.st_mode)
        or info.st_uid != os.getuid()
        or info.st_mode & 0o077
    ):
        raise PermissionError("Unsafe client file")
    token = KEY.read_text()
    if not re.fullmatch("[0-9a-f]{64}", token):
        raise ValueError("Invalid client credential")
    return token


def enrollment():
    digest = hashlib.sha256(credential(create=True).encode()).hexdigest()
    # Re-running this cannot re-enable a revoked credential.
    print(
        "insert into waterbe_mcp.clients(token_hash) values "
        f"('{digest}') on conflict do nothing returning expires_at"
    )


@asynccontextmanager
async def connect():
    async with (
        httpx2.AsyncClient(
            headers={"Authorization": "Bearer " + credential()},
            timeout=25,
            follow_redirects=False,
        ) as http,
        streamable_http_client(URL, http_client=http) as (reader, writer),
        ClientSession(reader, writer) as session,
    ):
        await session.initialize()
        yield session


async def invoke(session, name, args):
    result = await session.call_tool(name, args)
    if result.is_error:
        try:
            error = json.loads(result.content[0].text).get("state")
        except (ValueError, AttributeError, IndexError):
            error = None
        if error in {
            "approval_required",
            "expired",
            "device_unavailable",
            "baseline_mismatch",
            "refresh_required",
            "execution_unknown",
        }:
            raise ValueError(f"Cloud action: {error}. Check the original operation ID.")
        raise ValueError("Cloud tool refused or unavailable")
    return json.loads(result.content[0].text)


async def remote(name, **args):
    async with connect() as session:
        return await invoke(session, name, args)


def serve():
    sys.path.insert(0, str(ROOT / "scripts"))
    import waterbe_mcp as guides
    from mcp.server import MCPServer

    server = MCPServer(
        "waterbe-cloud",
        instructions="실장비 명령은 해당 사용자 요청과 별도 승인이 필요하다. waterbe_start와 담당 지침부터 확인한다.",
    )
    for tool in (guides.waterbe_find_guides, guides.waterbe_read_guide):
        server.tool(annotations=guides.LOCAL)(tool)

    @server.tool(annotations=guides.QUERY)
    async def waterbe_start() -> dict:
        """클라우드 조회 범위와 현재 지침 버전."""
        return {**await remote("waterbe_start"), "checkout": guides.source_version()}

    @server.tool(annotations=guides.QUERY)
    async def waterbe_list_operations() -> list:
        """수파베이스 조회 목록 및 입력 규격."""
        return await remote("waterbe_list_operations")

    @server.tool(annotations=guides.QUERY)
    async def waterbe_call(operation: str, parameters: dict | None = None) -> dict:
        """수파베이스에서 허용한 읽기 전용 작업만 호출한다."""
        return await remote(
            "waterbe_call", operation=operation, parameters=parameters or {}
        )

    @server.tool(annotations=guides.QUERY)
    async def waterbe_prepare_action(
        operation_id: str, operation: str, parameters: dict
    ) -> dict:
        """입력 검증과 승인용 지문 생성. 매장 작업을 실행하지 않는다."""
        return await remote(
            "waterbe_prepare_action",
            operation_id=operation_id,
            operation=operation,
            parameters=parameters,
        )

    @server.tool(annotations=guides.ACTION)
    async def waterbe_submit_action(
        operation_id: str, operation: str, parameters: dict
    ) -> dict:
        """사용자 요청과 별도 승인에 일치하는 작업을 1회 제출한다. 결과는 원 ID로 조회한다."""
        return await remote(
            "waterbe_submit_action",
            operation_id=operation_id,
            operation=operation,
            parameters=parameters,
        )

    @server.tool(annotations=guides.QUERY)
    async def waterbe_action_status(operation_id: str) -> dict:
        """원 ID의 승인·제출·처리 상태 확인. 작업을 반복하지 않는다."""
        return await remote("waterbe_action_status", operation_id=operation_id)

    server.run()


def approval_sql(preview):
    """Print a single-use grant for an administrator to review. No DB access."""
    # Hash only the validated, normalized server result. Never execute text
    # returned by a tool. SQL fields below come from closed sets or digests.
    payload = {k: preview[k] for k in ("operation_id", "operation", "parameters")}
    op = payload["operation"]
    oid = str(uuid.UUID(payload["operation_id"]))
    store = payload["parameters"]["store"]
    if store not in ("mapo", "mia", "mooner", "wangsimni", "wolgye") or op not in (
        "scale.products.refresh",
        "scale.texts.refresh",
        "scale.collect",
        "scale.day.read",
        "scale.product.change",
        "scale.text.change",
    ):
        raise ValueError("Unknown scope")
    data = json.dumps(
        payload, ensure_ascii=False, separators=(",", ":"), allow_nan=False
    )
    sha = hashlib.sha256(data.encode()).hexdigest()
    if sha != preview.get("fingerprint") or oid != payload["operation_id"]:
        raise ValueError("Re-prepare the exact request")
    client = hashlib.sha256(credential().encode()).hexdigest()
    print(
        "insert into waterbe_mcp.permits(operation_id,client_hash,action,store_id,fingerprint) "
        f"values ('{oid}','{client}','{op}','{store}','{sha}') returning operation_id,action,store_id,approved_at"
    )


def main():
    p = argparse.ArgumentParser()
    p.add_argument(
        "command",
        help="enroll-sql, approval-sql, stdio, list, start, prepare_action, submit_action, action_status or read name",
    )
    p.add_argument("parameters", nargs="?", default="{}")
    args = p.parse_args()
    if args.command == "approval-sql":
        approval_sql(json.load(sys.stdin))
    elif args.command == "enroll-sql":
        enrollment()
    elif args.command == "stdio":
        serve()
    else:
        parameters = (
            json.load(sys.stdin)
            if args.parameters == "-"
            else json.loads(args.parameters)
        )
        if args.command in (
            "prepare_action",
            "submit_action",
            "action_status",
            "start",
        ):
            request = remote("waterbe_" + args.command, **parameters)
        elif args.command == "list":
            request = remote("waterbe_list_operations")
        else:
            request = remote(
                "waterbe_call",
                operation=args.command,
                parameters=parameters,
            )
        print(json.dumps(asyncio.run(request), ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
