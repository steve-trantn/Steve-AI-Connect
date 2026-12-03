"""Entry point: python run.py --cad zwcad|autocad|revit|office [--progid ZWCAD.Application.2026] [--allow-script]"""
import argparse
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from stevecad.tools import build  # noqa: E402


def _preload():
    """Load numpy now, before the stdio transport starts reading stdin in another thread. On Windows, numpy's DLLs
    initialise their C runtime with GetFileType(stdin), which blocks while that read is pending: a tool that imports
    numpy for the first time (openpyxl does, e.g. export_xlsx, every Office tool) would hang forever."""
    try:
        import numpy  # noqa: F401
    except ImportError:
        pass


def main():
    _preload()
    ap = argparse.ArgumentParser(description="Steve CAD MCP server")
    ap.add_argument("--cad", choices=["zwcad", "autocad", "revit", "office"], required=True)
    ap.add_argument("--progid", default=None, help="ProgID override, e.g. ZWCAD.Application.2026")
    ap.add_argument("--allow-script", action="store_true", help="enable the run_script tool")
    a = ap.parse_args()
    if a.cad == "office":   # Word / Excel / PowerPoint files (python-docx, openpyxl, python-pptx): no CAD, no Office needed
        from stevecad.office import build_office
        build_office().run("stdio")
        return
    if a.cad == "revit":   # no COM: talks to the add-in inside Revit over a named pipe
        from stevecad.revit import build_revit
        build_revit().run("stdio")
        return
    allow = a.allow_script or os.environ.get("STEVECAD_ALLOW_SCRIPT") == "1"
    build(a.cad, a.progid, allow).run("stdio")


if __name__ == "__main__":
    main()
