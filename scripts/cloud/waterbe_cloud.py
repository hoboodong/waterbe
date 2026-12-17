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
        instructions="읽기 전용. waterbe_start와 담당 지침부터 확인한다.",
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

    server.run()


def main():
    p = argparse.ArgumentParser()
    p.add_argument("command", help="enroll-sql, stdio, list, or operation name")
    p.add_argument("parameters", nargs="?", default="{}")
    args = p.parse_args()
    if args.command == "enroll-sql":
        enrollment()
    elif args.command == "stdio":
        serve()
    else:
        if args.command == "list":
            request = remote("waterbe_list_operations")
        else:
            request = remote(
                "waterbe_call",
                operation=args.command,
                parameters=json.loads(args.parameters),
            )
        print(json.dumps(asyncio.run(request), ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
