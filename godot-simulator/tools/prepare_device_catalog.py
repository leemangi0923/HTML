"""Build the panel catalog from the preserved 2D layout and the servo port source."""
import json
import re
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[1]
REPO = PROJECT.parent
LAYOUT = REPO / "godot-workshop/assets/layout.json"

# Name, visual reference, terminal surface height, cell size, and case box.
# Heights and cross-sections are estimates. The legacy x/z plane is preserved.
DEVICE_RULES = {
    "mcb": ("2극 차단기", "LS BK63H · 사진 반영 기록", 34, (12, 10), (0, 34, 13, 35.2, 27, 56)),
    "fuse": ("퓨즈 홀더", "기존 웹 모델 · 30mm 유리관", 27, (13, 10), (0, 28, 13, 36, 12, 54)),
    "smps": ("스위칭 전원", "Autonics SPB-120-24 · 사진 반영 기록", 41, (9, 10), (0, 40, 15, 50, 19, 65)),
    "plc": ("PLC", "LS XGB · XBC-DN32H", 56, (7.8, 5.2), (0, 48, 14, 110, 16, 32)),
    "pos": ("위치결정 카드", "LS ELECTRIC · XBF-PD02A", 56, (7, 6), (0, 32, 0, 20, 33, 60)),
    "relay": ("릴레이와 소켓", "KH-RS-14M · 기존 웹 및 1단계 모델", 13, (6.7, 7.1), (2.5, 12, 17.7, 26, 21, 39.6)),
    "timer": ("타이머와 소켓", "KH-TDR-R8 · 기존 웹 모델", 15, (8.0, 9), (4, 15, 14, 32, 27, 44)),
    "xtb40": ("아이오 링크 40핀", "IOLINK XTB-40H · 기존 웹 모델", 14, (6.3, 6.0), (2, 11, 1, 145, 9, 15)),
    "tb": ("조립식 단자대 40P", "기존 웹 8.6mm 피치", 16, (7.5, 12), (1, 10, 16, 346, 5, 10)),
    "xtb50": ("아이오 링크 50핀", "IOLINK XTB-50H · 실물 사진 참고", 14, (6.3, 6.0), (2, 11, 1, 180, 9, 15)),
    "servo": ("서보 드라이버", "LS L7S 계열 · 사진 반영 기록", 55, (6, 5.4), (27, 48, 4, 23, 13, 144)),
}

# Measured closed assembly. Individual widths are estimated from the front photograph.
PLC_ASSEMBLY = {"dimensions_mm": [130, 60, 65], "plc_width_mm": 110, "members": ["PLC", "POS"]}

def later_servo_ports(html):
    """Read the two groups and PE position from the shared web terminal definition."""
    block = html.split("function devTerms(type)", 1)[1]
    block = block.split("else if (type === 'servo') {", 1)[1].split("else if", 1)[0]
    result = []
    for labels, x, z, pitch in re.findall(
        r"\[([A-Z0-9+,' ]+)\]\.forEach\(\(l, i\) => add\(l, (\d+), (\d+) \+ i \* ([\d.]+)",
        block,
    ):
        for index, label in enumerate(re.findall(r"'([^']+)'", labels)):
            result.append({"k": label, "x": float(x), "y": float(z) + index * float(pitch), "lab": label, "d": "up"})
    earth = re.search(r"add\('PE', ([\d.]+), ([\d.]+), 'PE'", block)
    if len(result) != 14 or earth is None:
        raise ValueError("Check the current servo terminal definition in index.html")
    result.append({"k": "PE", "x": float(earth[1]), "y": float(earth[2]), "lab": "PE", "d": "down"})
    return result

def coordinates(raw, kind, height, cell):
    x, z = round(raw["x"], 4), round(raw["y"], 4)
    if kind == "plc":
        x = round(x * PLC_ASSEMBLY["plc_width_mm"] / 120.0, 4)
        z = {4.3: 4.5, 10.9: 10.1, 84: 49.9, 90.6: 55.5}[z]
    sign = -1 if raw["d"] == "up" else 1
    screw = kind != "servo" or raw["k"] == "PE"
    y = height
    # On connector ports the mouth and tool contact share the visible top face.
    reach = cell[1] / 2
    tool = "screw" if screw else "lever"
    entry = [x, y - 3.8, round(z + sign * reach, 4)] if screw else [x, y, z]
    return {
        "key": raw["k"], "mark": raw["lab"] or raw["k"], "tool": tool,
        "contact_mm": [x, y, z], "mouth_mm": entry,
        "insertion_axis": [0, 0, -sign] if screw else [0, -1, 0],
        "tool_point_mm": [x, y, z] if screw else [round(x - 5.0, 4), y + 1.38, z],
        "tool_axis": [0, 1, 0],
    }

def main():
    original = json.loads(LAYOUT.read_text())
    servo_ports = later_servo_ports((REPO / "index.html").read_text())
    kinds = {}
    placements = []
    plc = next(item for item in original["devices"] if item["type"] == "plc")
    pos = next(item for item in original["devices"] if item["type"] == "pos")
    width, depth, _ = PLC_ASSEMBLY["dimensions_mm"]
    plc_width = PLC_ASSEMBLY["plc_width_mm"]
    # Preserve the center of the assembled pair on the DIN rail.
    assembly_x = (plc["x"] + pos["x"] + pos["w"] - width) / 2
    assembly_z = plc["y"] + (plc["h"] - depth) / 2
    for device in original["devices"]:
        kind = device["type"]
        unique_id = "SV" if kind == "servo" else device["name"]
        x, z = device["x"], device["y"]
        w, d = device["w"], device["h"]
        if kind == "plc":
            x, z, w, d = assembly_x, assembly_z, plc_width, depth
        elif kind == "pos":
            x, z, w, d = assembly_x + plc_width, assembly_z, width - plc_width, depth
        placements.append({"id": unique_id, "model": kind, "xy_mm": [x, z]})
        if kind in kinds:
            continue
        name, reference, height, cell, guard = DEVICE_RULES[kind]
        kinds[kind] = {
            "name": name, "appearance": reference,
            "outline_mm": [w, d],
            "profile_estimated": True,
            "case_box_mm": list(guard),
            "cell_mm": list(cell),
            "pin_source": "index.html · devTerms(servo)" if kind == "servo" else "godot-workshop/assets/layout.json",
            "ports": [coordinates(pin, kind, height, cell)
                      for pin in (servo_ports if kind == "servo" else device["terminals"])],
        }
    result = {
        "schema": 1, "units": "mm", "panel_mm": [original["panel"]["w"], original["panel"]["h"]],
        "panel_source": "godot-workshop/assets/layout.json",
        "frames": [{key: frame[key] for key in ("type", "x", "y", "w", "h")} for frame in original["frames"]],
        "devices": placements, "types": kinds,
        "plc_assembly": PLC_ASSEMBLY,
    }
    assert len({item["id"] for item in placements}) == len(placements) == 19
    assert sum(len(kinds[item["model"]]["ports"]) for item in placements) == 360
    pretty = json.dumps(result, ensure_ascii=False, indent=2)
    pretty = re.sub(r"\[\s+(-?[0-9]+(?:\.[0-9]+)?(?:,\s+-?[0-9]+(?:\.[0-9]+)?)+)\s+\]", lambda match: "[" + " ".join(match[1].split()) + "]", pretty)
    (PROJECT / "data/device_catalog.json").write_text(pretty + "\n")

if __name__ == "__main__":
    main()
