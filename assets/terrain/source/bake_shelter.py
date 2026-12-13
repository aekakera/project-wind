"""Optional offline landscape occlusion pass, run from the project directory.
Rebuilds assets/terrain/shelter.webp from the actual terrain and plant placements.
Requires a one-time Godot import, Godot 4 on PATH, NumPy and SciPy.
"""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess
import argparse

import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates

W, H = 3520, 2048
CELL = 2420.0/W
WORK = Path.cwd()

def godot(folder, script):
    path = folder / 'map_stage.gd'
    path.write_text(script, encoding='utf8')
    subprocess.run(['godot','--headless','--path',str(WORK),'--script',str(path)],check=True)

def get_map(folder):
    # GDNative headless driver does not maintain the automatic GPU instance
    # readback, so our world markers retain their creation transforms there.
    godot(folder, '''extends SceneTree
func _initialize():
    _read.call_deferred()
func _read():
    var scene=load("res://world.tscn").instantiate()
    root.add_child(scene)
    var f=FileAccess.open("%s",FileAccess.WRITE)
    f.store_buffer(scene.get_node("Terrain").get("_atlas").to_byte_array())
    f.close()
    var marks:=PackedFloat32Array()
    for node in scene.find_children("*","MultiMeshInstance3D",true,false):
        var id:=str(node.name).get_slice("_",0)
        var kind:=0
        if id in ["Fir","Beech","Silver","Juniper","Umbrella"]:
            kind=1
        elif id in ["Shale","Basalt"]:
            kind=2
        elif id in ["Heath","Rift"]:
            kind=3
        elif id=="Windfall":
            kind=4
        elif id in ["Fern","Foxfire"]:
            kind=5
        else:
            continue
        if not node.multimesh.has_meta("qa_transform"):
            continue
        for tr:Transform3D in node.multimesh.get_meta("qa_transform"):
            var q:Transform3D=node.global_transform*tr
            var p:=q.origin
            marks.append_array(PackedFloat32Array([kind,p.x,p.z,q.basis.x.x,q.basis.x.z,q.basis.z.x,q.basis.z.z]))
    f=FileAccess.open("%s",FileAccess.WRITE)
    f.store_buffer(marks.to_byte_array())
    f.close()
    scene.free()
    quit()
''' % ((folder/'terrain.f32').as_posix(),(folder/'groups.f32').as_posix()))
    field=np.fromfile(folder/'terrain.f32',dtype='<f4').reshape((513,881,4))
    groups=np.fromfile(folder/'groups.f32',dtype='<f4').reshape((-1,7))
    return field[:,:,0], groups

def skyline(height):
    # Compare opposing horizon slopes, not altitude. A featureless hillside
    # keeps its original value, and ambient light recedes near an actual fold.
    padded=np.pad(height,20,mode='edge')
    horizon=np.zeros_like(height)
    def neighbour(x,z):
        return padded[20+z:20+513+z,20+x:20+881+x]
    for dx,dz in ((1,0),(0,1),(1,1),(1,-1)):
        lo=np.full_like(height,-1.56)
        hi=lo.copy()
        for reach in (1,2,4,8,12,20):
            r=2.75*reach*np.hypot(dx,dz)
            lo=np.maximum(lo,np.arctan((neighbour(-dx*reach,-dz*reach)-height)/r))
            hi=np.maximum(hi,np.arctan((neighbour(dx*reach,dz*reach)-height)/r))
        horizon+=np.maximum(0.,lo+hi)*.25
    # Subcell centres are shared with the texture sampler in the shelf shader.
    softened=gaussian_filter(horizon,.72)
    x=(np.arange(W)+.5)/4
    z=(np.arange(H)+.5)/4
    result=np.empty((H,W),dtype='f4')
    for i in range(0,H,128):
        result[i:i+128]=map_coordinates(softened,np.meshgrid(z[i:i+128],x,indexing='ij'),order=1,mode='nearest')
    return result

def contacts(groups):
    contact=np.zeros((H,W),dtype='f4')
    # Smooth plant and crown masks. Pixel centres retain their sub-cell position.
    for kind,radius,peak in ((1,.93,1.31),(1,2.77,.495),(3,.646,.858),(5,.505,.372)):
        rows=groups[groups[:,0]==kind]
        x=(rows[:,1]+704.)/CELL-.5
        z=(rows[:,2]+704.)/CELL-.5
        strength=np.sqrt(np.abs(rows[:,3]*rows[:,6]-rows[:,4]*rows[:,5]))
        weights=np.minimum(1.33,strength)*float(peak)
        start=np.zeros_like(contact)
        for cx in (np.floor(x),np.floor(x)+1):
            for cy in (np.floor(z),np.floor(z)+1):
                falloff=(1.-abs(cx-x))*(1.-abs(cy-z))
                np.add.at(start,(np.clip(cy.astype(int),0,H-1),np.clip(cx.astype(int),0,W-1)),falloff*weights)
        sigma=radius/CELL
        contact+=gaussian_filter(start,sigma)*(np.pi*2*sigma*sigma)
    # Large foreground rocks and fallen trunks cast elongated ambient contacts.
    for kind,x,z,ux,uz,vx,vz in groups[(groups[:,0]==2) | (groups[:,0]==4)]:
        cx=(x+704.)/CELL-.5
        cz=(z+704.)/CELL-.5
        ru,rv=(1.34,.32) if kind==4 else (.82,1.01)
        radius=3.0*max(ru,rv)*max(abs(ux)+abs(uz),abs(vx)+abs(vz))/CELL+1
        a,b=max(0,int(cx-radius)),min(W,int(cx+radius)+1)
        c,d=max(0,int(cz-radius)),min(H,int(cz+radius)+1)
        dx=(np.arange(a,b)-cx)*CELL
        dz=(np.arange(c,d)[:,None]-cz)*CELL
        # A minimum blur avoids pinpricks at subpixel rocks.
        u=(dx*ux+dz*uz)/(ru*(ux*ux+uz*uz+.079))
        v=(dx*vx+dz*vz)/(rv*(vx*vx+vz*vz+.079))
        contact[c:d,a:b]+=2.24*np.exp(-.5*(u*u+v*v))
    return contact

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--raw',type=Path,help='write R8 instead of replacing the resource')
    args=parser.parse_args()
    if not (WORK/'world.tscn').is_file():
        parser.error('run from the project directory')
    with TemporaryDirectory() as loc:
        folder=Path(loc)
        terrain,groups=get_map(folder)
        print('Groups:',np.bincount(groups[:,0].astype(int)))
        if np.count_nonzero(groups[:,0]==1)<1:
            raise RuntimeError('No trees found in world.tscn')
        shelter=skyline(terrain)*.924+contacts(groups)
        q=np.clip(np.rint(np.exp(-shelter)*255.),0,255).astype('u1')
        print('Min / mean / max:',q.min(),round(float(q.mean()),2),q.max())
        if args.raw:
            q.tofile(args.raw)
            return
        path=folder/'shelter.r8'
        q.tofile(path)
        godot(folder,'''extends SceneTree
func _initialize():
    var bytes:=FileAccess.get_file_as_bytes("%s")
    var img:=Image.create_from_data(%d,%d,false,Image.FORMAT_R8,bytes)
    var encoded:=img.save_webp_to_buffer(false)
    var verify:=Image.new()
    if verify.load_webp_from_buffer(encoded)!=OK:
        quit(1)
        return
    verify.convert(Image.FORMAT_R8)
    if verify.get_data()!=bytes:
        quit(2)
        return
    var output:=FileAccess.open("res://assets/terrain/shelter.webp",FileAccess.WRITE)
    if not output:
        quit(3)
        return
    output.store_buffer(encoded)
    output.close()
    quit()
''' % (path.as_posix(),W,H))

if __name__=='__main__':
    main()
