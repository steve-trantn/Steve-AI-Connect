"""Smaller tools/list: the automatic 'title' of every argument only repeats its name, yet every AI session reads it. Answers are compact too."""
import functools
import inspect

import pydantic_core
from mcp.server.fastmcp import Image
from mcp.types import CallToolResult, ContentBlock


def _strip(o, parent=""):
    if isinstance(o, dict):
        return {k: _strip(v, k) for k, v in o.items() if not (k == "title" and parent != "properties")}
    return [_strip(x) for x in o] if isinstance(o, list) else o


def _compact(fn):
    """Answers as compact JSON, once: the SDK indents them (up to 4x longer) and sends lists twice. Pictures pass as they are."""
    @functools.wraps(fn)
    async def w(*a, **k):
        r = fn(*a, **k)
        if inspect.isawaitable(r):
            r = await r
        if r is None or isinstance(r, (str, Image, CallToolResult)):
            return r
        if isinstance(r, (list, tuple)) and any(isinstance(x, (Image, ContentBlock)) for x in r):
            return r
        return pydantic_core.to_json(r, fallback=str).decode()
    return w


def slim(mcp):
    for t in mcp._tool_manager.list_tools():
        t.parameters = _strip(t.parameters)
        t.fn, t.is_async = _compact(t.fn), True
        t.fn_metadata = t.fn_metadata.model_copy(update={"output_schema": None, "output_model": None, "wrap_output": False})
    return mcp


# may write a file or open one: these still ask although their drawing changes can be undone
ASK = {"culvert_batch", "new_drawing", "open_drawing", "undo"}   # undo: may take back the person's own work


def safe_tools(mcp, only_read=False) -> list[str]:
    """Tools the user agreed to in the terms (app/dieu-khoan.txt, 4a) once for all: reading, and changes UNDO takes back.
    server/safe-tools.json holds the result for the installer; tests/fast.py keeps the two equal."""
    return sorted(t.name for t in mcp._tool_manager.list_tools() if t.name not in ASK and (
        t.annotations.readOnlyHint or not only_read and t.annotations.destructiveHint is False))
