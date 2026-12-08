# Usage

## Invoke the Skill explicitly

Use the skill name in the request when you want its full safety and validation workflow:

~~~text
Use $create-3d-model to create a low-poly desk lamp.
Inspect the current scene first. Do not delete or rename existing objects.
Save a blockout checkpoint and a final version.
Capture and inspect screenshots at both stages.
Export a GLB as the primary model and keep the versioned Blender source.
~~~

The skill also activates naturally for Blender scene inspection, modeling, material, lighting, rendering, and export tasks when it is installed.

## Include a useful modeling brief

Specify the choices that materially affect geometry:

- subject and intended use;
- visual style;
- real dimensions or relative scale;
- required moving parts or separate objects;
- target polygon budget;
- reference images and which view matters most;
- final file or export formats;
- whether existing scene objects may be changed;
- required camera, material, or lighting treatment.

If information is missing, the skill prefers reversible, low-impact assumptions and asks only when a choice would substantially change the deliverable.

## Prompt recipes

### Safe addition to an existing scene

~~~text
Use $create-3d-model to add a 1.8 m tall low-poly floor lamp beside the sofa.
Inspect the scene first and preserve all existing objects, collections,
materials, lights, and cameras. Put new objects in COL-floor-lamp.
Show me a blockout screenshot before adding details, then inspect a final render.
Save to a new versioned Blender file.
~~~

### Reference-driven prop

~~~text
Use $create-3d-model to model the attached handheld radio as a game prop.
Match the front silhouette and major control placement.
Assume unseen depth conservatively and list those assumptions.
Target under 8,000 triangles. Validate front and three-quarter views.
Save the Blender source and export GLB.
~~~

### Image or multiview reconstruction

~~~text
Use $create-3d-model to reconstruct the object in the attached front and side images.
Register the views before adding depth, identify any contradictions, and treat the front
silhouette as authoritative. Validate both views, export GLB, and preserve the Blender source.
~~~

### Modify only named objects

~~~text
Use $create-3d-model to add scale-appropriate bevels and improve shading only
on GEO-chair_seat and GEO-chair_back. Do not apply modifiers or touch other
objects. Inspect before and after images from the same view.
~~~

### Structural inspection without mutation

~~~text
Use $create-3d-model to inspect the current scene without changing it.
Report object names, dimensions, polygon counts, unapplied transforms,
non-manifold meshes, and any visible shading problems.
Label anything that cannot be visually verified.
~~~

### Export validation

~~~text
Use $create-3d-model to export COL-product as GLB.
Do not modify unrelated scene content. Verify the exported file is non-empty,
reopen it when practical, and report the export path and remaining caveats.
~~~

## What a good completion report contains

- Names and roles of created or changed objects.
- Important dimensions, topology counts, and modifier state.
- Confirmation that unrelated existing objects were preserved.
- Images inspected at blockout and final checkpoints.
- Clickable primary model, versioned Blender source, preview, and requested export paths.
- Assumptions, ambiguities, or anything structurally verified but visually unverified.

## External assets and generators

BlenderMCP can expose Poly Haven, Sketchfab, Hyper3D, Hunyuan3D, and similar services. The skill keeps them disabled by default because they may download content, require credentials, incur costs, or transmit data. Enable one only when the user explicitly requests it and understands the relevant terms.
