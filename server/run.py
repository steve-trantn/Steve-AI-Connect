"""Entry point: python run.py --cad zwcad|autocad|revit [--progid ZWCAD.Application.2026] [--allow-script]"""
import argparse
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from stevecad.tools import build  # noqa: E402


def own_stdio():
    """Keep the client's pipes for the protocol only. Standard input becomes NUL and standard output becomes stderr, so
    (1) a library loaded later (numpy asks GetFileType(stdin)) cannot hang on the pipe being read by the transport,
    (2) nothing a DLL or child process prints can corrupt the answers. numpy is then loaded only when a tool needs it."""
    fin, fout = os.dup(0), os.dup(1)
    null = os.open(os.devnull, os.O_RDWR)
    os.dup2(null, 0)
    try:
        os.dup2(2, 1)
    except OSError:   # started without stderr
        os.dup2(null, 1)
    os.close(null)
    sys.stdin = open(fin, "r", encoding="utf-8")
    sys.stdout = open(fout, "w", encoding="utf-8")


def main():
    ap = argparse.ArgumentParser(description="Steve CAD MCP server")
    ap.add_argument("--cad", choices=["zwcad", "autocad", "revit"], required=True)
    ap.add_argument("--progid", default=None, help="ProgID override, e.g. ZWCAD.Application.2026")
    ap.add_argument("--allow-script", action="store_true", help="enable the run_script tool")
    a = ap.parse_args()
    own_stdio()
    if a.cad == "revit":   # no COM: talks to the add-in inside Revit over a named pipe
        from stevecad.revit import build_revit
        build_revit().run("stdio")
        return
    allow = a.allow_script or os.environ.get("STEVECAD_ALLOW_SCRIPT") == "1"
    build(a.cad, a.progid, allow).run("stdio")


if __name__ == "__main__":
    main()
