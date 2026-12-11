extends SceneTree
# Render the BS rig in camera space at a candidate hip pose + measure.
# Args via env: POSE="x,y,z,pitch,yaw,roll" CLIP=idle T=0.5 OUT=name
func _init() -> void:
	var root: Window = get_root(); root.size = Vector2i(1280,720)
	var env := Environment.new(); env.background_mode=Environment.BG_COLOR; env.background_color=Color(0.45,0.45,0.45)
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_energy=0.85
	var w:=WorldEnvironment.new(); w.environment=env; root.add_child(w)
	var sun:=DirectionalLight3D.new(); sun.light_energy=1.25; sun.shadow_enabled=false; sun.rotation=Vector3(deg_to_rad(-50),deg_to_rad(-30),0); root.add_child(sun)
	var fill:=OmniLight3D.new(); fill.position=Vector3(0,0.12,-0.45); fill.omni_range=1.6; fill.light_energy=0.55; root.add_child(fill)
	var cam:=Camera3D.new(); cam.fov=77; cam.near=0.01; cam.far=50; cam.current=true; root.add_child(cam)
	var pose_s := OS.get_environment("POSE")
	if pose_s == "": pose_s = "0.16,-0.17,-0.45,0.18,0.42,0.12"
	var pv := pose_s.split(",")
	var gun_root := Node3D.new(); root.add_child(gun_root)
	gun_root.position = Vector3(float(pv[0]),float(pv[1]),float(pv[2]))
	gun_root.rotation = Vector3(float(pv[3]),float(pv[4]),float(pv[5]))
	var rig := TryHardsFpvBsRig.new(); gun_root.add_child(rig)
	for pair in [["WRIST_R","right_wrist_euler"],["WRIST_L","left_wrist_euler"]]:
		var ev := OS.get_environment(pair[0])
		if ev != "":
			var ep := ev.split(",")
			rig.set(pair[1], Vector3(float(ep[0]),float(ep[1]),float(ep[2])))
	await process_frame; await process_frame
	print("active=", rig.active, " clip=", rig.current_clip())
	var clip := OS.get_environment("CLIP")
	if clip != "":
		rig.play_clip(clip)
		var t := float(OS.get_environment("T")) if OS.get_environment("T")!="" else 0.5
		rig.player.seek(rig.clip_length(clip)*t, true)
		rig.player.pause()
	for i in 8:
		rig.advance(1.0/60.0)
		await process_frame
	for bn in ["L_wrist_04","L_point1_09","L_middle1_012","L_pink1_021","L_thumb1_05","L_palm_016","R_wrist_027","R_point1_032","R_middle1_036","R_pink1_045","R_thumb1_028","R_palm_040"]:
		var bi: int = rig.skeleton.find_bone(bn)
		print("bone ",bn," rigpos=",rig._bone_rig_xf(bi).origin," det=",rig._bone_rig_xf(bi).basis.determinant())
	print("hand_dist R,L=", rig.hand_distances(), " blend=", rig.left_blend())
	print("wristR=", rig.wrist_rig_pos("R"), " wristL=", rig.wrist_rig_pos("L"))
	print("elbowR=", rig.elbow_rig_pos("R"), " elbowL=", rig.elbow_rig_pos("L"))
	# VM FOV 77 projection (clip shader in game)
	for hp in ["HP_tip","HP_gun","HP_Hand_Left_IK","HP_sight","HP_sight_front","HP_mag"]:
		var wp: Vector3 = rig.hardpoints[hp].global_position
		print(hp, " world=", wp, " vm_frac=", _vm_frac(wp))
	# gun screen width from mesh AABB corners
	var minx:=9.0; var maxx:=-9.0; var miny:=9.0; var maxy:=-9.0
	var meshes:Array=[]; _collect(rig.gun_parts, meshes)
	for m in meshes:
		var mi: MeshInstance3D=m
		if mi.mesh==null: continue
		var box: AABB = mi.global_transform * mi.mesh.get_aabb()
		for cx in [box.position.x, box.position.x+box.size.x]:
			for cy in [box.position.y, box.position.y+box.size.y]:
				for cz in [box.position.z, box.position.z+box.size.z]:
					var f:=_vm_frac(Vector3(cx,cy,cz))
					if f.x>-1:
						minx=minf(minx,f.x); maxx=maxf(maxx,f.x); miny=minf(miny,f.y); maxy=maxf(maxy,f.y)
	print("gun_frac x ",minx,"..",maxx," width=",maxx-minx," y ",miny,"..",maxy)
	# barrel line distance to centre px (1280x720)
	var a:=_vm_frac(rig.hardpoints["HP_barrel_base"].global_position)*Vector2(1280,720)
	var b:=_vm_frac(rig.hardpoints["HP_tip"].global_position)*Vector2(1280,720)
	var c:=Vector2(640,360)
	var d: float = absf((b-a).cross(c-a))/(b-a).length()
	print("barrel_line_px=", d, " sight_px=",a," tip_px=",b)
	var out := OS.get_environment("OUT")
	if out=="": out="hip1"
	root.get_texture().get_image().save_png("/home/hatch/workspace/try-hards-godot/out/fpv-rebuild/renders/%s.png"%out)
	print("PROBE DONE ", out); quit(0)
func _vm_frac(wp: Vector3) -> Vector2:
	if wp.z >= -0.001: return Vector2(-2,-2)
	var th:=tan(deg_to_rad(77.0*0.5)); var asp:=1280.0/720.0
	return Vector2(0.5+ (wp.x/-wp.z)/(th*asp)*0.5, 0.5-(wp.y/-wp.z)/th*0.5)
func _collect(n: Node, out: Array) -> void:
	if n is MeshInstance3D: out.append(n)
	for ch in n.get_children(): _collect(ch,out)
