"""Footballer: the current model. Build this file; the iterations are its history.

    .venv/bin/python -m meshcraft build models/player/player.py

iter_01_form -> iter_02_fit -> iter_03_slope -> iter_04_polish (each imports the
one before and changes only what its docstring critique names).
"""
import iter_04_polish as final

TITLE = "Footballer"
EXPECT, RULER, VIEWS = final.EXPECT, final.RULER, final.VIEWS
NOTES = ["1 m tall, faces +Z, feet on y = 0. Parts: head, hair, shirt, shorts, hand/leg/sock/boot/studs/laces _l/_r"]
build, build_parts, build_at, build_lods = final.build, final.build_parts, final.build_at, final.build_lods
