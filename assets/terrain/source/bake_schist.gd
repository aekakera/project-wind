extends SceneTree
# Tileable bevel, fracture and aggregate map. A small warp fractures large
# plates and a second population of chips wears away the exposed edges.
const N:=1024
var field:=PackedFloat32Array()

func noise(x:float,y:float,s:int,t:int)->float:
	var a:=floori(x)
	var b:=floori(y)
	var u:=smoothstep(0.,1.,x-a)
	var v:=smoothstep(0.,1.,y-b)
	var p:=posmod(a,s)
	var q:=(p+1)%s
	var j:=posmod(b,t)*256
	var k:=(posmod(b,t)+1)%t*256
	return lerpf(lerpf(field[p+j],field[q+j],u),lerpf(field[p+k],field[q+k],u),v)

func seam(x:float,y:float,s:int,t:int)->Vector2:
	var a:=floori(x)
	var b:=floori(y)
	var first:=99.
	var second:=99.
	var tint:=0.
	for j in range(b-1,b+2):
		for i in range(a-1,a+2):
			var k:=posmod(i,s)+256*posmod(j,t)
			var dx:=absf(i+.09+field[k]*.82-x)
			var dy:=absf(j+.12+field[k+151]*.76-y)
			var dist:=maxf(dx,dy)+.34*minf(dx,dy)
			if dist<first:
				second=first
				first=dist
				tint=field[k+93]
			elif dist<second:
				second=dist
	return Vector2(second-first,tint)

func _initialize()->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=210534
	field.resize(256*260)
	for i in field.size():field[i]=rng.randf()
	var h:=PackedFloat32Array()
	h.resize(N*N)
	var bytes:=PackedByteArray()
	bytes.resize(N*N*4)
	for j in N:
		for i in N:
			var u:=i/float(N)
			var v:=j/float(N)
			var broad:=noise(4*u,5*v,4,5)-.5
			var coarse:=noise(16*u,28*v,16,28)-.5
			var sharp:=noise(58*u,112*v,58,112)-.5
			var grit:=noise(124*u,255*v,124,255)-.5
			var v1:=v+.039*broad+.006*coarse+.0021*sharp+.0014*grit
			var u1:=u+.041*noise(7*u,4*v,7,4)+.011*coarse+.0041*sharp
			var a:=seam(u1*6,v1*10,6,10)
			var b:=seam(u1*19,v1*35,19,35)
			var chips:=smoothstep(.26,.65,b.y+.33*coarse+.47*sharp)
			var groove:=1.-smoothstep(.01,.108,a.x)
			var chip:=(1.-smoothstep(.013,.153,b.x))*chips
			var strata:=noise(u*14,v1*154,14,154)-.5
			var p:=j*N+i
			var relief:=.34*smoothstep(.0,.32,a.x)+.16*a.y+.087*b.y*chips+.08*sharp+.031*grit+.035*strata+.019*rng.randf()
			h[p]=relief+.31*coarse+.18*broad-.17*groove-.071*chip
			var hue:=.45+.42*(a.y-.5)+.28*(b.y-.5)*chips+.154*strata+.21*sharp+.13*grit+.17*coarse
			bytes[4*p+2]=roundi(255.*clampf(hue,0.,1.))
			bytes[4*p+3]=roundi(255.*clampf(1.-.78*groove-.52*chip-.26*(1.-smoothstep(.023,.362,a.x)),0.,1.))
	for j in N:
		for i in N:
			var p:=j*N+i
			var x:=h[j*N+(i+N-1)%N]-h[j*N+(i+1)%N]
			var y:=h[(p+N*N-N)%(N*N)]-h[(p+N)%(N*N)]
			var normal:=Vector3(x,y,.206).normalized()
			bytes[p*4]=roundi(127.5+127.5*normal.x)
			bytes[p*4+1]=roundi(127.5+127.5*normal.y)
	var result:=Image.create_from_data(N,N,false,Image.FORMAT_RGBA8,bytes)
	result.generate_mipmaps()
	print("SCHIST ",ResourceSaver.save(result,"res://assets/terrain/schist.res",ResourceSaver.FLAG_COMPRESS))
	quit()
