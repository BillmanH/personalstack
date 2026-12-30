import argparse
import json
import sys
from pathlib import Path

import bpy
from mathutils import Vector


def main() -> None:
    parser = argparse.ArgumentParser(description="Package a surface PLY in a standalone Blender file.")
    parser.add_argument("mesh", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--report", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])

    if not bpy.app.background:
        raise RuntimeError("Run this script with Blender --background to protect interactive scenes.")
    mesh_path = args.mesh.resolve(strict=True)
    output_path = args.output.resolve()
    if output_path.suffix.lower() != ".blend":
        raise ValueError("The output filename must end in .blend.")
    if output_path.exists():
        raise FileExistsError(f"Refusing to overwrite {output_path}")
    report = args.report.read_text(encoding="utf-8-sig") if args.report else None

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.wm.ply_import(filepath=str(mesh_path))
    objects = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
    if len(objects) != 1 or not objects[0].data.polygons:
        raise ValueError("The imported PLY must contain one surface mesh, not just points.")
    obj = objects[0]
    obj.name = "Basement_Reconstruction"
    obj["source_mesh"] = str(mesh_path)
    scene = bpy.context.scene
    scene.name = "Basement Study"
    scene["scale_status"] = "Unscaled reconstruction; dimensions are not real-world measurements."
    if report is not None:
        bpy.data.texts.new("Reconstruction report").write(report)

    corners = [obj.matrix_world @ Vector(corner) for corner in obj.bound_box]
    center = sum(corners, Vector()) / len(corners)
    radius = max((corner - center).length for corner in corners)
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                area.spaces.active.region_3d.view_location = center
                area.spaces.active.region_3d.view_distance = max(radius * 2.5, 0.1)
                area.spaces.active.clip_end = max(radius * 100, 1000)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(output_path), check_existing=False)
    print(json.dumps({
        "blend_file": str(output_path),
        "mesh_objects": len(objects),
        "vertices": len(obj.data.vertices),
        "faces": len(obj.data.polygons),
    }))


if __name__ == "__main__":
    main()
