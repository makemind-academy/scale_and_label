#!/usr/bin/env python3
"""scale-and-label: the price is made in exactly one place; the ledger total is the labels added up, not a second calculation."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "tools"))
from appplayer import AppPlayer  # noqa: E402
from mcpclient import Server  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
SERVER = os.path.join(HERE, "scale_server")
CAP = os.path.join(HERE, "captures")

with Server(["dart", "run", "bin/server.dart"], cwd=SERVER) as s:
    assert s.call("scale.put", {"code": "PORK", "grams": -386})["notice"] == "refused: put something on the pan"
    printed = []
    for code, grams in (("PORK", 386), ("BEEF", 212), ("SIDE", 150)):
        s.call("scale.put", {"code": code, "grams": grams})
        st = s.call("scale.print")
        printed.append(float(st["rows"][-1]["price"].lstrip("$")))
    day = s.call("scale.day")
    assert abs(float(day["total"].lstrip("$")) - sum(printed)) < 0.005, (day["total"], printed)
    src = open(os.path.join(SERVER, "bin", "server.dart")).read()
    assert src.count("round()") == 1, "rounding happens in exactly one place"

ap = AppPlayer()
ap.register_server("com.makemind.sample.scale", "Scale", server_dir=SERVER)
ap.restart()
ap.open_server("com.makemind.sample.scale")
ap.wait_text("ON THE PAN")
ap.tap("Pork belly 386 g")
ap.wait_text("$11.50")             # 2.98 × 3.86 = 11.5028, rounded to the payable cent
ap.shot(f"{CAP}/01_on_the_pan.png")
ap.tap("Print label")
ap.wait_text("printed")
ap.tap("Beef brisket 212 g")
ap.wait_text("$8.80")              # 4.15 × 2.12 = 8.798, rounded to the payable cent
ap.tap("Print label")
ap.wait_text("2 labels")
ap.tap("Ledger →")
ap.wait_text("LABELS PRINTED")
ap.expect_aligned("$", min_rows=2)
ap.shot(f"{CAP}/02_ledger.png")
print("scale-and-label: two labels printed from the pan, the ledger adds them up")
