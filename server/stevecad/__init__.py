"""Steve CAD MCP - lets AI assistants drive ZWCAD / AutoCAD over COM. (c) Steve Tran."""
__version__ = "3.1.0"

import os

# numpy (loaded by openpyxl) otherwise reserves memory for every CPU thread: ~750 MB per server on a 32-thread PC
os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")
