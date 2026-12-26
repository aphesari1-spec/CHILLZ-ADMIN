#!/usr/bin/env python3
"""Builds test/CHILLZ-Test.rbxlx: a small safe test experience that bundles the modules locally.

Usage: python3 test/build_place.py [--autotest]
Open the result in Roblox Studio (e.g. through Vinegar) and press Play (F5).
"""
import os
import sys
from xml.sax.saxutils import escape

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "test", "CHILLZ-Test.rbxlx")
AUTOTEST = "--autotest" in sys.argv

_ref = [0]


def ref():
    _ref[0] += 1
    return "RBX%d" % _ref[0]


def src(path):
    with open(os.path.join(ROOT, path), encoding="utf-8") as f:
        text = f.read()
    assert "]]>" not in text, path
    return text


def script(cls, name, source):
    return (
        '<Item class="%s" referent="%s"><Properties><string name="Name">%s</string>'
        '<ProtectedString name="Source"><![CDATA[%s]]></ProtectedString></Properties></Item>'
        % (cls, ref(), name, source)
    )


def wrapped(path):
    # The modules are written as chunks that read `...`; wrap them so require() returns that chunk.
    return "return function(...)\n" + src(path) + "\nend\n"


def cf(x, y, z):
    return (
        '<CoordinateFrame name="CFrame"><X>%s</X><Y>%s</Y><Z>%s</Z>'
        "<R00>1</R00><R01>0</R01><R02>0</R02><R10>0</R10><R11>1</R11><R12>0</R12>"
        "<R20>0</R20><R21>0</R21><R22>1</R22></CoordinateFrame>" % (x, y, z)
    )


def part(name, size, pos, color, cls="Part", extra=""):
    return (
        '<Item class="%s" referent="%s"><Properties><string name="Name">%s</string>'
        '<bool name="Anchored">true</bool>%s'
        '<Vector3 name="size"><X>%s</X><Y>%s</Y><Z>%s</Z></Vector3>'
        '<Color3uint8 name="Color3uint8">%s</Color3uint8>%s</Properties></Item>'
        % (cls, ref(), name, cf(*pos), size[0], size[1], size[2], color, extra)
    )


def rgb(r, g, b):
    return 4278190080 + (r << 16) + (g << 8) + b


def item(cls, name, children="", props=""):
    return (
        '<Item class="%s" referent="%s"><Properties><string name="Name">%s</string>%s</Properties>%s</Item>'
        % (cls, ref(), name, props, children)
    )


# ---- world: ground, spawn, wall, stairs, tower (fly / noclip / click-tp targets) ----
world = [
    part("Baseplate", (512, 16, 512), (0, -8, 0), rgb(70, 76, 90)),
    part("SpawnLocation", (12, 1, 12), (0, 0.5, 0), rgb(90, 145, 255), "SpawnLocation", '<bool name="Neutral">true</bool>'),
    part("Wall (noclip test)", (40, 20, 2), (0, 10, 25), rgb(190, 90, 90)),
    part("Tower (fly test)", (10, 80, 10), (-60, 40, 0), rgb(110, 200, 140)),
    part("Far platform (click TP test)", (30, 2, 30), (90, 30, 90), rgb(240, 200, 90)),
]
for i in range(8):
    world.append(part("Step%d" % i, (10, 1, 4), (40, 0.5 + i, -10 - i * 4), rgb(120, 130, 160)))

modules = "".join(
    script("ModuleScript", n, wrapped("src/modules/%s.lua" % n))
    for n in [
        "config_theme", "ui", "bubble", "infbaseplate", "features", "pages", "vcb", "reanim", "avatar",
        "reanim_core", "reanim_tricks", "reanim_pair", "reanim_mimic",
        "reanim_blend", "reanim_keyframes", "avatar_wear", "nametags",
    ]
)
bundle = item(
    "Folder",
    "CHILLZ",
    script("ModuleScript", "main", wrapped("src/main.lua")) + item("Folder", "modules", modules),
)

workspace_props = '<bool name="FilteringEnabled">true</bool>'
if AUTOTEST:
    workspace_props = ""
workspace_children = "".join(world)

xml = (
    '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
    'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
    'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">'
    '<Meta name="ExplicitAutoJoints">true</Meta>'
    + item(
        "Workspace",
        "Workspace",
        workspace_children,
        '<bool name="AutoTest">true</bool>' if False else "",
    )
    + item("ReplicatedStorage", "ReplicatedStorage", bundle)
    + item(
        "StarterPlayer",
        "StarterPlayer",
        item("StarterPlayerScripts", "StarterPlayerScripts", script("LocalScript", "Harness", src("test/harness.lua"))),
    )
    + "</roblox>"
)

if AUTOTEST:
    # Attributes are awkward to hand-write in XML, so autotest is switched on from the script source instead.
    xml = xml.replace('workspace:GetAttribute("AutoTest")', "true")

with open(OUT, "w", encoding="utf-8") as f:
    f.write(xml)
print("wrote", OUT, "(autotest)" if AUTOTEST else "")
