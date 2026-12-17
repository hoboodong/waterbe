"""On-demand, local STDIO access to the Waterbe guide index only."""
import argparse
import asyncio
import json
import os
from pathlib import Path
import sys
from typing import Any

ROOT = Path(__file__).resolve().parents[2]
os.environ['WATERBE_ROOT'] = str(ROOT)
sys.path.insert(0, str(ROOT / 'scripts'))
from mcp import Client, StdioServerParameters
from mcp.server import MCPServer
import waterbe_mcp as local

server = MCPServer('waterbe-cloud-guides', title='워터비 로컬 문서',
                   instructions='저장소 문서만 조회합니다. 운영 서비스 연결과 작업 실행은 제공하지 않습니다.',
                   log_level='WARNING')


@server.tool(annotations=local.LOCAL, structured_output=True)
def waterbe_start() -> dict[str, Any]:
    """로컬 문서 확인 범위와 커밋을 확인한다."""
    return {'source':local.source_version(), 'scope':'local_guides_only',
            'callable_operations':[], 'live_connected':False}


@server.tool(annotations=local.LOCAL, structured_output=True)
def waterbe_find_guides(query: str = '') -> dict[str, Any]:
    """등록된 워터비 지침을 검색한다."""
    return local.waterbe_find_guides(query)


@server.tool(annotations=local.LOCAL, structured_output=True)
def waterbe_read_guide(path: str, start_line: int = 1, max_lines: int = 160) -> dict[str, Any]:
    """등록된 워터비 지침만 읽는다."""
    return local.waterbe_read_guide(path, start_line, max_lines)


async def check():
    params = StdioServerParameters(command=sys.executable,
        args=['-B',str(Path(__file__).resolve()),'--stdio'])
    async with Client(params, mode='legacy', read_timeout_seconds=30) as client:
        names = {t.name for t in (await client.list_tools()).tools}
        assert names=={'waterbe_start','waterbe_find_guides','waterbe_read_guide'}
        assert not (await client.list_resources()).resources
        start = await client.call_tool('waterbe_start',{})
        assert not start.is_error and not start.structured_content['live_connected']
        found = await client.call_tool('waterbe_find_guides',{'query':'저울'})
        assert not found.is_error and found.structured_content['count']>0
        read = await client.call_tool('waterbe_read_guide',{'path':'WATERBE_GUIDE.md','max_lines':2})
        assert not read.is_error and read.structured_content['path']=='WATERBE_GUIDE.md'
        try:
            local.guide_info('../not-a-guide.md')
        except ValueError:
            pass
        else:
            raise AssertionError('path check')
        print(json.dumps(dict(scope='local_guides_only', tools=sorted(names),
              live_connected=False, matches=found.structured_content['count'])))


if __name__=='__main__':
    p=argparse.ArgumentParser()
    g=p.add_mutually_exclusive_group(required=True)
    g.add_argument('--stdio',action='store_true')
    g.add_argument('--check',action='store_true')
    g.add_argument('--find')
    args=p.parse_args()
    if args.stdio: server.run(transport='stdio')
    elif args.check: asyncio.run(check())
    else: print(json.dumps(waterbe_find_guides(args.find),ensure_ascii=False))
