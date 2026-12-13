"""Offline editable landform recipe. The game loads the baked resource, not Python.
Optional rebake from project root: python assets/terrain/source/sculpt.py
Requires NumPy + SciPy and godot on PATH. The final row stores hydrology curves.
"""
from pathlib import Path
import subprocess, tempfile
import numpy as np
from scipy.interpolate import CubicSpline, PchipInterpolator
from scipy.ndimage import map_coordinates, gaussian_filter
from scipy.spatial import cKDTree

N=513
L=704.0
u=np.linspace(-L,L,N)
x,z=np.meshgrid(u,u)
rng=np.random.default_rng(7633126)

def sat(x):return np.clip(x,0,1)
def mix(a,b,t):return a+(b-a)*t
def ss(a,b,v):
    t=sat((v-a)/(b-a))
    return t*t*(3-2*t)
def field(step):
    n=int(np.ceil(2*L/step))+4
    m=rng.standard_normal((n,n))
    return map_coordinates(m,[(z+L)/step+1,(x+L)/step+1],order=3)
def oval(X,Z,rx,rz):return ((x-X)/rx)**2+((z-Z)/rz)**2
def river(t):
    zp=[-704,-640,-577,-501,-445,-372,-290,-218,-190,-150,-104,-58,-4,40,107,164,215,299,375,469,535,620,704]
    xp=[-338,-324,-282,-245,-215,-171,-119,-111,-85,-47,-38,3,36,49,100,130,116,173,244,241,222,239,296]
    wp=[70,92,98,108,100,102,94,59,38,19,21,24,16,13,16,16,14,18,16,17,29,25,16]
    c=CubicSpline(zp,xp,bc_type='natural')(t)
    w=PchipInterpolator(zp,wp)(t)+1.85*np.sin(t*.08)+.92*np.cos(.17*t)
    return c,w,12+t*0
# A cliff-bounded basin. Overlapping warped shelves, not a continuous height noise.
c,w,level=river(z)
n110,n62,n30,n14,n7,n4=[field(f) for f in (110,62,30,14,7,4)]
U=x+12*n62+5*n30+2.2*n14+n7*.9
V=z+10*n110+6*field(35)+2.4*field(12)+field(6)
shore=np.abs(x-c)-w
h=17+4.0*n110+1.9*n62+.5*n30
for X,Z,R,S,Y,edge,tilt in [
    # Windward plateau and lower eastern shelves.
    (-64,340,178,143,45,21, -19), (9,307,98,73,86,8,7),
    (-160,263,112,85,56,11,-4),(-261,126,150,119,54,10,-18),
    (-344,107,115,142,68,12,10), (-478,221,169,130,78,12,25),
    (-441,260,116,70,102,8,15),(-539,333,102,110,127,11,0),
    (-383,455,225,129,75,11,-21),(-295,485,155,88,98,11,-21),
    (-265,529,77,50,115,10,-14), (-83,488,101,110,50,7,11),
    (67,573,165,108,46,9,-14), (44,649,115,103,71,11,18),
    (-161,637,162,100,62,9,13),(-450,682,220,180,90,10,-14),
    # Upper western shoulder, notch and cloud ring.
    (-224,-65,129,141,37,8,17), (-293,-32,101,105,56,6,-6),
    (-395,-104,182,154,83,10,7), (-437,-109,130,91,104,11,-12),
    (-410,-321,190,190,115,13,-13), (-366,-344,142,141,145,10,21),
    (-355,-419,120,88,172,10,-29), (-460,-453,102,108,191,9,-22),
    (-540,-523,120,116,214,11,18),(-601,-450,171,168,173,11,-3),
    (-582,-221,157,154,150,13,15),(-636,-49,159,123,136,9,34),
    (-613,142,142,221,122,10,37),(-545,572,236,96,145,11,-30),
    # Long eastern walls around the reservoir; valley deliberately open to north.
    (244,-320,286,215,57,9,-12),(216,-288,183,187,83,9,-25),
    (320,-374,153,162,115,10,-32),(385,-389,99,131,136,12,-32),
    (456,-489,113,102,164,12,22),(563,-531,151,117,185,10,11),
    (-12,-611,146,197,58,8,15), (43,-583,123,118,92,9,-19),
    (136,-670,185,152,127,10,-7),(226,-677,140,106,144,11,4),
    (-1,-421,88,71,45,9,15),(49,-285,80,74,55,7,-24),
    (324,-145,166,123,59,11,9),(362,-95,120,118,74,8,-2),
    (414,8,148,147,95,11,87),(530,-155,113,229,113,10,-5),
    (541,-212,89,150,142,12,10),(604,133,164,249,131,12,7),
    (530,274,98,132,142,13,39),(360,289,95,113,65,8,-13),
    (384,311,86,77,82,9,24),(519,558,177,154,116,11,-13),
    (419,506,75,94,65,8,9),(572,518,105,138,152,13,-12),
    (406,654,102,100,81,12,-22), (266,73,86,57,43,9,17),
    (307,98,71,57,56,11,24),(240,168,69,67,31,9,16),
    # Low shale ledges on the valley floor.
    (-80,132,115,61,36,8,21),(-52,99,73,42,44,7,-9),
    (-75,-29,42,40,30,6,-19),(118,-55,74,62,30,7,-2),
    (81,521,103,45,36,7,-13),(83,426,93,65,28,8,10),
    (14,159,38,36,31,7,11),(198,407,36,33,27,6,-7),
    (-190,-236,42,32,55,7,-10), (-218,-289,56,47,58,8,36)
]:
    a=np.deg2rad(tilt)
    A=(U-X)*np.cos(a)+(V-Z)*np.sin(a)
    B=(V-Z)*np.cos(a)-(U-X)*np.sin(a)
    radius=(np.abs(A/R)**2.4+np.abs(B/S)**2.4)**(1/2.4)
    ledge=ss(-edge*.55,edge*.65,(1-radius)*min(R,S))
    top=Y+1.5*n62+1.3*n30+.28*n14+(1-ledge)*(2*n7+n4)
    h=np.maximum(h,mix(h,top,ledge))
# Submerged slope, sand strand and ledges at the water's edge.
land=h
wet=level+np.clip(.24*shore,-7,4)+.48*n7+.21*n4
h=mix(wet,np.maximum(h,16),ss(3,27+ss(0,32,h-19)*-10,shore))
# Two spring-fed overflows. Every pool has an analytic ceiling in terrain.gd.
# A north-south trough on a western-facing shelf: creates a complete lip and plunge pool.
for X,Z,H,W,D,base_x,base_z in [(154,-104,84,11,46,53,-30),(-187,-264,55,5,30,-128,-267)]:
    dx=x-X
    dz=z-Z
    span=W*2.35+2
    breaks=np.maximum(.0,4*n14+3*n30+1.6*n7+4)
    bank=ss(span+13,span+2,np.abs(dx)-breaks)*ss(-D-27,-D-10,dz+breaks)*ss(43,20,dz)
    edge=ss(7.8,2.38,dz+.22*n4-breaks*ss(W,span+3,np.abs(dx)))
    h=mix(h,mix(15+1.4*n7,H+3.9+.49*n7,edge),bank)
    # Narrow shelf-length feeder, broad pool at head.
    wide=W*(1+0.78*np.exp(-((dz+.68*D)/(D*.25))**2))
    trench=ss(-D-7,-D+2,dz+.76*n7)*ss(wide+2.35,wide-2,np.abs(dx+1.28*np.sin(dz*.18)+.78*n7))
    h=mix(h,np.minimum(h,H-2-.5*n7-.69*np.maximum(0,dz)**2),trench*ss(8,5,dz))
    # A channel back into the main basin.
    tt=np.linspace(0,1,100)
    for k in [0]:
        Xs=mix(X,base_x,tt*tt)
        Zs=mix(Z,base_z,tt)+np.sin(np.pi*tt)*23.
        dd,_=cKDTree(np.stack((Xs,Zs),1)).query(np.stack((x,z),-1))
        dd+=.8*n7
        out=ss(2.6,8,dz)
        if W<10: out=np.maximum(out,ss(19,35,dx))
        h=mix(h,np.minimum(h,level+np.clip((dd-W)*.31,-3,6)),ss(W+22,W+3,dd)*out)
# Two alpine tarns on the lower meadows.
for X,Z,R,S in [(-93,45,37,16),(110,390,34,21),(-155,383,46,23),(302,-43,35,15)]:
    lagoon=(((U-X)/R)**2+((V-Z)/S)**2)**.5
    h=mix(h,12+(lagoon-1)*3.,ss(1.7,.9,lagoon))
h+=ss(-1.5,6,h-12)*(.14*n7+.055*n4)
# Bridle paths, graded bends and accessible shallow ford.
roads=[
[(0,290,86),(-38,306,81),(-85,285,68),(-101,231,54),(-147,185,40),(-189,181,40),(-235,149,51),(-250,110,54)],
[(-250,110,54),(-277,64,50),(-259,29,44),(-209,9,38),(-171,-28,31),(-138,-99,23),(-111,-126,18),(-81,-150,13.3),(-68,-150,11.9),(-26,-150,11.9),(-15,-150,12.85),(20,-165,25),(73,-189,40),(117,-221,55),(190,-228,70),(232,-257,79),(210,-310,83)],
[(-138,-99,23),(-175,-148,35),(-223,-152,47),(-254,-196,62),(-308,-224,83),(-353,-251,105),(-367,-291,124),(-320,-312,143),(-293,-343,164),(-299,-367,172),(-310,-410,172)]]
paths=np.zeros_like(h)
road_d=np.full_like(h,1e3)
for road in roads:
    p=np.asarray(road)
    d=np.r_[0,np.cumsum(np.linalg.norm(np.diff(p[:,:2],axis=0),axis=-1))]
    a=np.arange(0,d[-1],.5)
    pts=CubicSpline(d,p[:,:2],axis=0)(a)
    ys=PchipInterpolator(d,p[:,2])(a)
    dd,ii=cKDTree(pts).query(np.stack((x,z),axis=-1))
    # Smooth roll-off, continuous in transverse direction.
    top=ys[ii]+.03*np.minimum(dd,6)+.08*n14
    amount=ss(26,5,dd)
    h=mix(h,top,amount)
    paths=np.maximum(paths,ss(3.3,.42,dd+.17*n4))
    road_d=np.minimum(road_d,dd)
for X,Z,R,Y in [(-299,-367,12,172),(0,290,14,86),(-250,110,24,54),(210,-310,15,83),(-310,-410,32,172)]:
    D=np.hypot(x-X,z-Z)
    h=mix(h,Y,ss(R+18,R+4,D))
    paths*=ss(R-5,R+3,D)
# The launch ramp reaches the actual lip. Keep the last complete flat row at z=277.75.
edge=277.75-ss(8,78,np.abs(x))*(9+6*n14+5*n30)
cut=ss(edge,edge-7.5,z)*ss(-67,-33,x)*ss(117,84,x)*ss(164,224,z)
bench=19+1.6*n30+.45*n7+ss(196,235,z)*14+ss(240,249,z)*12
h=mix(h,np.minimum(h,bench),cut)
# Macro-field canopy clustering; suppress around the start sightline and path.
forest=sat((field(38)+.77*field(19)+.65*field(77)+.1)*.52)
forest*=ss(4.5,10,road_d)*(1-.97*ss(125,12,abs(x))*ss(100,270,z))
mottle=sat(.49+n110*.13+n62*.086+n30*.065+n14*.046+n7*.024)
# V2: the old coastline, all shallows and both falls stay fixed. Only submerged
# beds of the protected northern basin are deepened, away from the dry paths.
d=np.hypot((x+160.)*.93,(z+360.)*.77)
depth_mask=ss(2.6,6.6,12.-h)*ss(157.,45.,d)
carve=-2.83+.54*n30+.25*n7+.11*n4
h=mix(h,np.maximum(-3.85,carve),depth_mask)
h=mix(h,-3.4,ss(33.,21.,np.hypot(x+160,z+360))*ss(2.6,6.6,12.-h))
data=np.zeros((N+1,N,4),dtype='<f')
data[:-1]=np.stack((h,paths,forest,mottle),-1)
data[-1,:,:3]=np.stack(river(u),1)
# Save a native Image resource: exported projects do not need raw file filters.
project=Path(__file__).resolve().parents[3]
with tempfile.TemporaryDirectory() as td:
    raw=Path(td)/'heights.bin'
    data.tofile(raw)
    pack=Path(td)/'pack.gd'
    pack.write_text('''extends SceneTree
func _initialize():
    var img = Image.create_from_data(513, 514, false, Image.FORMAT_RGBAF, FileAccess.get_file_as_bytes("%s"))
    var err = ResourceSaver.save(img, "res://assets/terrain/shelves.res", ResourceSaver.FLAG_COMPRESS)
    quit(err)
'''%raw.as_posix(), encoding='utf-8')
    subprocess.run(['godot','--headless','--path',str(project),'--script',str(pack)],check=True)
print('Surface range:',h.min(),h.max())
