# Basement pipes: video-to-3D process review

Status: whole-video alignment was attempted. The largest connected 43-view
component has been meshed, saved in one Blender file, and reopened for validation,
with missing coverage documented. Real-world scaling remains outstanding.

## Goal and scope

Build a Blender-editable study model of the pipes and fittings in
[the source video](../data/video/basement_pipes.mp4), with surrounding structure
included only where it helps explain placement and routing.

- Prioritize recognizable shapes, connections, relative placement, and editability.
- Approximate proportions are acceptable initially. Establish real-world scale
  later using measurements; allow manual correction in Blender.
- Do not treat the result as an engineering survey or verified as-built model.
- Do not infer pipe function, internal connectivity, or hidden routing from
  appearance alone.

This document records the tool decision, candidate methods, and review gates.
COLMAP installation, full-video candidate extraction at 2 fps with contact sheets,
and sparse trials through the remaining sheets until a starter model was obtained
were separately approved.
Dense reconstruction and meshing of sheet #1 were subsequently approved.
Whole-video alignment and packaging in one Blender file were subsequently
approved. After disconnected components were found, the user chose the largest
connected reconstruction with missing coverage documented. Cloud uploads remain
unapproved.

## Confirmed tool decision

Use **COLMAP** for camera estimation and photogrammetry reconstruction. Blender
remains the destination for editable pipe modeling, cleanup, and eventual scaling.
Nerfstudio and Instant-NGP are not part of the selected workflow.

Tool selection does not establish footage suitability or approve implementation.
The proposed route is a small COLMAP reference reconstruction followed by clean
modeling in Blender, subject to the review gates below.

### Local installation

- Installed the official **COLMAP 4.2.1 Windows x64 CUDA build** on 2026-11-30
  under `%LOCALAPPDATA%\Programs\COLMAP\4.2.1`.
- Verified the downloaded archive against its GitHub release SHA256 digest.
- Verified command-line startup; COLMAP reports version 4.2.1 with CUDA support.
  An NVIDIA GeForce RTX 3090 with 24 GB VRAM is detected. GPU SIFT extraction and
  matching were subsequently exercised successfully in the sheet #7 trial.
  GPU dense stereo and meshing later completed on sheet #1.
- Added the installation directory to the user PATH and a COLMAP Start menu
  shortcut. Open a new terminal to use `colmap -h` or `colmap gui`; existing
  applications such as VS Code may need restarting to pick up the PATH change.
- Installation did not process the video. Candidate extraction and the sheet #7
  sparse trial were subsequently approved and completed as recorded below.

## Source and current evidence

| Item | Known information |
| --- | --- |
| Source | `data/video/basement_pipes.mp4` |
| Duration | Approximately 82.17 seconds |
| Video | 1920 x 1080, HEVC, approximately 29.95 fps average |
| Primary subject | Pipes and fittings, confirmed by the user |
| Intended destination | Blender |
| Accuracy target | Approximate initially; eventually scaled |

File metadata and extracted output integrity have been checked. All 164 candidate
frames have been tested for whole-video sparse alignment, as recorded below.
Complete scene coverage was not recovered. Metric accuracy remains unverified.
General risks below are not findings about every part of the footage.

## What can be recovered

Video provides multiple views, not direct measurements. Useful automatic depth
recovery generally requires camera translation, overlapping views, and stable,
recognizable features. Rotating a camera in place is not equivalent to moving
around an object.

Smooth or reflective pipes, repeated fittings, motion blur, low light, and hidden
surfaces can defeat matching or produce false geometry. A convincing rendered
view does not establish correct shape.

Without a known measurement or another reliable scale source, image-based
reconstruction has no verified absolute scale. One measurement can set uniform
scale, but cannot repair local distortion; independent measurements are needed
to check that.

## Candidate approaches

| Approach | What it produces | Advantages for this project | Limitations and effort |
| --- | --- | --- | --- |
| Manual modeling from selected video views | Curves/cylinders, fittings, and simple context meshes | Directly editable; clean geometry; practical when pipes are smooth or partially obscured | Hands-on work; depth and routing may remain ambiguous; perspective matching needs care |
| Photogrammetry: structure-from-motion plus multi-view stereo | Estimated cameras, sparse points, then dense points/mesh | Can recover spatial relationships and provide a shared reference for modeling | Requires usable parallax and features; may miss thin pipes, merge adjacent surfaces, or create noisy fittings |
| Hybrid: reconstruction reference plus manual pipe modeling | Rough spatial scaffold with clean, separate pipe geometry | Balances automation and Blender editability; unreliable surfaces need not become final geometry | Includes both a reconstruction trial and manual cleanup; reference still needs validation |
| NeRF or Gaussian splatting | Primarily a novel-view representation; geometry export depends on the method | Potentially useful for visual reference and inspecting captured viewpoints | Not inherently a clean editable mesh; export and conversion can introduce artifacts; not the default shape-recovery route |
| AI single-image/video-to-3D generation | An inferred model, potentially including unseen surfaces | Could help with a rough conceptual blockout | May invent fittings, routing, and hidden geometry; unsuitable as evidence of the actual scene |

### Selected reconstruction tool and supporting tools

- **Blender:** manual pipe modeling, reference alignment, cleanup, scale, and final
  organization. Camera tracking is a possible alignment aid, not automatic
  complete scene reconstruction.
- **COLMAP (selected):** camera estimation and a photogrammetry reference.
  The Windows CUDA build is installed; GPU SIFT extraction and matching have run
  successfully. Verify dense-stage resource requirements and execution before
  assuming the full dense workflow is viable.
- **FFmpeg:** candidate for reproducible frame extraction and contact sheets.
  FFmpeg and ffprobe are available in the current environment.
- **Nerfstudio (not selected):** retained in the comparison for reference only.
  Reconsidering neural reconstruction would require a separate decision.

Process proposal using COLMAP: **a small hybrid feasibility trial, with manual modeling as
the fallback**. If footage review shows little usable translation or feature
coverage, skip automatic reconstruction and work from reference views instead.
There is no reason to process the entire video before testing one useful section.

## Proposed staged process

### 1. Review the footage and define a representative section

After approval, inspect the video and prepare a timestamped contact sheet.

- Identify shots, camera movement, blur, focus changes, and exposure changes.
- Mark visible pipe runs, junctions, fittings, supports, and useful structural
  reference points.
- Check whether important shapes are visible from genuinely different viewpoints.
- Choose one short section containing a pipe run, a fitting or junction, and
  enough surrounding detail to assess alignment.
- Record blind spots and questions rather than filling them in.

**Review gate:** agree on the pilot section, target objects, and whether the
footage supports a photogrammetry trial. If not, choose manual reference modeling
or request additional footage.

### 2. Prepare a small, traceable reference set

#### Approved candidate extraction

Run the PowerShell [extraction script](../scripts/Export-VideoFrames.ps1) from the
repository root:

```powershell
.\scripts\Export-VideoFrames.ps1
```

The script uses the existing FFmpeg installation, without Python dependencies:

- Extracts full-resolution PNG candidates at 2 fps into `data/images`.
  Source display rotation is applied automatically: this video's upright images
  are 1080 x 1920, although its encoded dimensions are 1920 x 1080.
- Writes timestamped contact sheets, 25 candidates per sheet, into
  `data/frame-review`, separate from COLMAP's image input.
- Saves `frames.csv`, `extraction.json`, and diagnostic logs alongside the sheets.
  Timestamps identify positions on the sampled timeline, not exact original-frame
  presentation timestamps; fixed-rate sampling can drop or duplicate source frames.
- Refuses nonempty output directories to prevent accidental overwrites or mixed
  extraction runs. Failed runs retain partial outputs and logs for inspection.

Parameters `-InputVideo`, `-OutputDirectory`, `-ReviewDirectory`, and
`-FramesPerSecond` support subsequent projects or separately approved sampling
changes. Default paths are relative to the script, independent of the current
working directory.

This full-video candidate set is for coverage review, not an instruction to run
COLMAP on every extracted frame. Select a smaller pilot set after review.

Completed extraction: **164 PNGs at 1080 x 1920** and **7 contact sheets**.
All images and sheets passed decoding checks; the manifest covers sample times
from 0 to 81.5 seconds. Existing-output protection and invalid-rate rejection
were also verified.

#### Selection after extraction

- Preserve the original video unchanged.
- Select sharp frames based on overlap and viewpoint change, not simply every
  frame or a fixed high frame rate. A provisional pilot budget is 30-80 frames,
  adjusted to actual coverage.
- Retain source timestamps and record extraction settings.
- Avoid mixing shots, changing zoom levels, or substantially different camera
  calibrations without accounting for them.
- Keep original frames alongside any resized or masked derivatives.
- Reserve several useful viewpoints for later visual comparison.

**Review gate:** confirm that frame quality and coverage are adequate before
spending time on dense geometry.

### 3. Test the chosen reconstruction route

#### Sheet #7 trial result

The user selected contact sheet #7 for the first trial. It contains only 14
frames: `frame_000151.png` through `frame_000164.png`, sampled at 75.0-81.5 seconds.
Visual review shows substantial blur and a move away from the pipes toward
other subjects near the end.

- Workspace: `data/colmap/sheet-07`; selected filenames and timestamps are saved
  there, alongside the COLMAP database, logs, and `result.json`.
- Used a shared SIMPLE_RADIAL camera with estimated, not measured, intrinsics.
- GPU SIFT feature extraction and sequential matching completed successfully.
- Sparse mapping failed with "No images with matches."
- A bounded exhaustive-matching retry checked all **91 possible image pairs**.
  It found 65 raw descriptor matches in total, at most 20 in one pair, but **zero
  geometrically verified pairs** meeting the 15-inlier threshold.
- Both mapping attempts used a minimum saved model size of 3 images for this
  small pilot and a 120-second mapper time limit. Geometric acceptance thresholds
  were not relaxed.
- Outcome: **no sparse model**, registered cameras, or usable point cloud was
  produced. No dense processing was attempted.

The sampled set does not currently support initialization; this is not evidence
that the whole video is unusable. Review earlier, sharper overlapping views or
consider a denser sample of a short pipe-focused interval before another trial.
The subsequent sheet #1 trial below provided a starter model.

#### Sheet #1 starter model

After approval to try the remaining sheets until a starter model was obtained,
sheet #1 succeeded. The search stopped there; sheets #2-#6 were not processed.

| Metric | Result |
| --- | --- |
| Input | Frames `frame_000001.png`-`frame_000025.png`, 0.0-12.0 seconds |
| Registered images | 25 of 25 |
| Saved components | 1 |
| Reconstructed 3D points | 1,452 |
| Observations | 6,618 |
| Mean track length | 4.56 images per point |
| Mean reprojection error | 1.02 pixels |

Used GPU SIFT extraction and exhaustive matching for this small 25-image set,
with a shared SIMPLE_RADIAL camera and estimated intrinsics. The mapper used
8 threads, a minimum saved model size of 3 images, and a 120-second limit;
geometric acceptance thresholds were not relaxed.

Outputs in `data/colmap/sheet-01`:

- `sparse/0`: native COLMAP model, including cameras and point tracks.
- [starter.ply](../data/colmap/sheet-01/starter.ply): colored sparse point cloud.
- `model-text`: text exports for inspection.
- `result.json`, selected-frame manifest, and stage/analysis logs.
- [Registered-point overlay](../data/colmap/sheet-01/registered-points-frame-000019.jpg):
  green circles mark observations linked to reconstructed 3D points in the
  9-second source view. Visual inspection confirms support on pipe runs and the
  prominent fitting, not just the surrounding walls.

Verified the exported image/point counts, finite 3D coordinates, and PLY vertex
count. This is an **unscaled sparse point cloud**, not a solid pipe mesh. Low
reprojection error and image support do not independently establish correct
depth or dimensions; the subsequently generated dense mesh also requires visual
inspection.

To view it in COLMAP, launch `colmap gui`, choose **File > Import model**, and
select `data/colmap/sheet-01/sparse/0`. The PLY export contains points only;
it has no surface faces and will not render as solid pipes in Blender.

#### Headless dense reconstruction and Blender mesh export

COLMAP's command-line tools run without opening its GUI. The
[meshing script](../scripts/Convert-ColmapToMesh.ps1) operates on an existing sparse
model; it does not rerun frame extraction or sparse reconstruction:

```powershell
.\scripts\Convert-ColmapToMesh.ps1
```

If the current terminal has not picked up COLMAP's user PATH:

```powershell
.\scripts\Convert-ColmapToMesh.ps1 -ColmapPath "$env:LOCALAPPDATA\Programs\COLMAP\4.2.1\COLMAP.bat"
```

Stages: image undistortion, GPU PatchMatch stereo with geometric consistency,
dense point fusion, and Poisson surface meshing. Defaults use the sheet #1 model,
an image long-edge limit of 1600 pixels, Poisson depth 10, GPU 0, and 8 CPU threads.
These are pilot resource/detail settings, not accuracy guarantees. Source PNGs
remain unchanged.

Outputs are saved separately in `data/colmap/sheet-01/dense`, including
`fused.ply` (dense points), `meshed-poisson.ply` (surface mesh), stage logs,
settings, and a result summary with vertex/face counts. The script refuses
nonempty output directories and stops explicitly on failed stages, empty point
clouds, or meshes without faces; partial results and logs are retained.

Import `meshed-poisson.ply` using Blender's **File > Import > Stanford PLY (.ply)**.
Unlike the starter PLY, this file contains faces. It is not a UV-textured asset
and retains the sparse model's arbitrary scale and orientation. Poisson meshing
may bridge adjacent pipes, close unseen areas, or introduce other false surfaces;
inspect it against the video before treating it as a useful study mesh.

Parameters allow a different sparse model, source image directory, empty output
directory, executable path, image-size limit, meshing depth, thread count, or GPU.

Completed the default headless run on sheet #1:

| Output | Result |
| --- | --- |
| Fused dense cloud | 76,519 points |
| Surface mesh | 23,933 vertices, 43,036 triangular faces |
| Blender import file | [meshed-poisson.ply](../data/colmap/sheet-01/dense/meshed-poisson.ply) |

An independent binary-payload check verified every mesh coordinate is finite,
every triangle references valid vertices without repeated indices, and the PLY
payload is complete. Details are recorded in `dense/mesh-validation.json`.
Overwrite protection, missing-model/executable errors, and invalid-size rejection
also passed targeted checks. These checks validate file structure, not the
accuracy or visual quality of the reconstructed surfaces.

#### Whole-video alignment and single-file Blender packaging

All 164 candidate frames were tested in two separate workspaces:

- `data/colmap/full-scene`: GPU SIFT with exhaustive matching produced separate
  components containing 43 and 6 registered views. The larger component has
  2,759 sparse points and a mean reprojection error of 0.995 pixels.
- `data/colmap/full-scene-learned`: CPU ALIKED extraction and brute-force matching
  produced components of 34, 11, and 3 views, without establishing alignment
  between the larger scene fragments. The LightGlue CPU matcher exited natively,
  including with a single worker, so that backend was not used for the result.
- Learned GPU inference could not load `cublasLt64_12.dll`. This is a missing
  CUDA 12 runtime dependency, not evidence that the working NVIDIA driver is too
  old. At the user's request, CUDA was left unchanged and the learned retry used
  CPU. Regular COLMAP GPU dense stereo remains usable.

The user chose the **largest connected SIFT component**, rather than placing
unaligned fragments together with invented relative positions.
`data/colmap/full-scene/coverage.json` records inclusion/exclusion for every
candidate frame and is embedded in the resulting Blender file as the text block
**Reconstruction report**.

Coverage is **43 of 164 candidate views**: frames 1-35, 52-58, and 160. The other
121 views are excluded from the selected component. This is a larger connected
study model, **not a complete reconstruction of everything in the video**.
It retains arbitrary scale and orientation.

The existing dense-meshing script accepts the global model directly:

```powershell
.\scripts\Convert-ColmapToMesh.ps1 `
    -ModelDirectory .\data\colmap\full-scene\sparse\0 `
    -OutputDirectory .\data\colmap\full-scene\dense
```

Once meshing completes, use the
[Blender packaging script](../scripts/Export-MeshToBlend.py) with Blender's bundled
Python, not a regular Python/uv interpreter:

```powershell
& 'C:\Program Files\Blender Foundation\Blender 5.1\blender.exe' `
    --background --factory-startup --python-exit-code 1 `
    --python .\scripts\Export-MeshToBlend.py -- `
    .\data\colmap\full-scene\dense\meshed-poisson.ply `
    .\data\colmap\full-scene\basement-reconstruction.blend `
    --report .\data\colmap\full-scene\coverage.json
```

This saves one scene containing one mesh object and its imported color data;
the original images are not added as image planes. No external PLY is needed to
open the saved mesh. The exporter rejects point-only PLYs and existing output
files, and refuses to reset an interactive Blender scene. A pilot export was
reopened headlessly and verified to preserve its vertex/face counts and valid
Blender mesh data; overwrite and point-only rejection checks also passed.

Completed result:

- [basement-reconstruction.blend](../data/colmap/full-scene/basement-reconstruction.blend):
  one scene and one mesh object with **42,470 vertices and 77,372 triangles**.
- Fused dense cloud: **147,309 points**.
- [Surface PLY](../data/colmap/full-scene/dense/meshed-poisson.ply) remains available
  for other modeling tools.
- Reopened the final Blender file headlessly and verified counts, valid mesh data,
  finite coordinates, triangular faces, the embedded 43/164-view coverage report,
  and no linked Blender library or external texture dependency.
- Saved the final verification in `basement-reconstruction.validation.json`.

The file is self-contained for viewing/editing the recovered mesh. Missing scene
areas are not filled with invented geometry. It remains an unscaled, untextured
study reconstruction, not a complete or dimensionally certified scene.

#### Sparse-to-dense review gates

For the hybrid route:

1. Estimate cameras and a sparse point cloud first.
2. Inspect camera placement and whether the pilot forms one coherent
   reconstruction, rather than disconnected or folded components.
3. Check that the **pipes themselves**, not just the background, have useful
   multi-view support.
4. Attempt dense points or a mesh only if sparse alignment is useful.

For the manual route:

1. Align reference views as far as the footage supports.
2. Block out the same pilot using simple centerlines, cylinders, and fittings.
3. Compare it against multiple views before adding detail.

**Review gate:** continue only if the result explains the visible routing and
relative placement. If automatic recovery fails, distinguish poor frame selection
from insufficient capture; agree on a bounded retry or switch to manual work.
Do not repeatedly tune a failing full-scene reconstruction.

### 4. Build editable geometry in Blender

- Keep reconstruction output separate as a reference, not the final pipe model.
- Use curves with bevels for suitable pipe runs, and separate fitting meshes
  where bends, branches, and diameter changes need control.
- Model actual junctions deliberately; crossing silhouettes alone do not prove
  pipes connect.
- Add only enough surrounding structure to understand placement.
- Distinguish observed, approximate, and inferred parts. Leave unresolved hidden
  routing absent or clearly marked.
- Keep the working geometry editable; create converted mesh copies only when
  an export requires them.

**Review gate:** check the pilot in several source views, then approve expansion
to the rest of the visible scene.

### 5. Establish scale and validate

- Obtain an accessible, identifiable measured distance between visible points.
  Prefer a longer baseline over estimating a fitting's size from appearance.
- Set Blender units explicitly and apply one consistent scene scale.
- Check additional independent distances in different parts of the scene.
  Record measured versus modeled lengths and any discrepancy.
- Do not silently use a nominal pipe size as a measured outside diameter.
- Compare silhouettes, bends, junction locations, and spacing against reserved
  video views. Separate perspective errors from geometry errors.

If measurements are unavailable, label the model **unscaled / provisional** and
retain a documented path to scaling it later. If one scale fits one area but not
another, revisit the geometry instead of claiming metric accuracy.

**Review gate:** agree on acceptable deviations after seeing the pilot. No
numerical accuracy is promised before measurements exist.

### 6. Package the approved result

Proposed deliverables after implementation is approved:

- A `.blend` scene with separate collections for references, editable pipes,
  fittings, context, and uncertain geometry.
- A frame/timestamp manifest, reconstruction settings, and measurement notes.
- Comparison views showing known successes and remaining gaps.
- Optional mesh exports, such as OBJ or GLB, if a downstream need is identified.
  Point clouds and meshes may both use PLY; verify the actual contents and
  import path rather than assuming a point cloud is a surface mesh.

The `.blend` file should preserve editable source geometry even when exported
formats cannot represent it.

## Proposed acceptance checklist

- [ ] Pilot route and representative section approved before reconstruction.
- [ ] Required visible pipe runs and fittings inventoried.
- [ ] Connections agree with available views; unresolved connections are marked.
- [ ] Major shapes agree across multiple views, not just one attractive angle.
- [ ] Editable geometry is separate from reconstruction reference data.
- [ ] Unknown and inferred areas are distinguishable from observed geometry.
- [ ] Scale is documented as measured or provisional.
- [ ] If scaled, independent measurement discrepancies are recorded.
- [ ] Saved Blender file reopens with its required references available.

## Decisions for our next review

1. Approve footage review and contact-sheet creation as the first implementation
   step, or revise the scope.
2. Choose hybrid versus manual after reviewing actual coverage.
3. Identify any must-have fittings or pipe runs that deserve priority.
4. Decide whether additional footage and a few physical measurements are feasible.
5. Agree on the effort budget and dense-reconstruction settings for the detected
   RTX 3090; validate actual GPU execution during the approved pilot.

No hosted processing is proposed. Any external upload, paid service, or new
dependency should be reviewed separately.

## Technical references

- [COLMAP tutorial](https://colmap.github.io/tutorial.html): sparse-to-dense
  workflow and capture requirements, including texture, overlap, and viewpoint
  change.
- [Nerfstudio geometry export](https://docs.nerf.studio/quickstart/export_geometry.html):
  point-cloud and mesh exports, including model-specific meshing constraints.

These references describe tool capabilities, not verified compatibility with the
current machine or evidence that this particular video will reconstruct well.
