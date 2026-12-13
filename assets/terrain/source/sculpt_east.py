"""Optional V2 eastern watershed bake; no runtime Python requirement.
From project root: python assets/terrain/source/sculpt_east.py
Requires NumPy, SciPy and Godot 4 on PATH. The V1 grid is read only.
"""
import numpy as np
from pathlib import Path
from scipy.ndimage import map_coordinates, gaussian_filter
from scipy.interpolate import CubicSpline, PchipInterpolator
from scipy.spatial import cKDTree
import tempfile
import subprocess

ROOT=Path(__file__).resolve().parents[3]
def run_gd(code):
    with tempfile.TemporaryDirectory() as td:
        script=Path(td)/'bake.gd'
        script.write_text('extends SceneTree\nfunc _initialize():\n'+code, encoding='utf-8')
        subprocess.run(['godot','--headless','--path',str(ROOT),'--script',str(script)],check=True)

def get_core():
    with tempfile.TemporaryDirectory() as td:
        raw=Path(td)/'core.bin'
        run_gd('''    var h: Image=load("res://assets/terrain/shelves.res")
    var f=FileAccess.open("%s",FileAccess.WRITE)
    f.store_buffer(h.get_data())
    f.close()
    quit()
''' %raw.as_posix())
        return np.fromfile(raw,dtype='<f4').reshape((514,513,4))[:-1]
core=get_core()
rng=np.random.default_rng(1083805)
x,z=np.meshgrid(np.linspace(704.,1716.,369),np.linspace(-704.,704.,513))
def sat(x):return np.clip(x,0.,1.)
def mix(a,b,t):return a+(b-a)*t
def ss(a,b,v):
    t=sat((v-a)/(b-a))
    return t*t*(3-2*t)
def field(step):
    m=rng.standard_normal((int(np.ceil(1408/step))+5,int(np.ceil(1012/step))+5))
    return map_coordinates(m,[(z+704)/step+1,(x-704)/step+1],order=3)
def oval(X,Z,R,S,angle=0.):
    a=np.deg2rad(angle)
    A=(U-X)*np.cos(a)+(V-Z)*np.sin(a)
    B=(V-Z)*np.cos(a)-(U-X)*np.sin(a)
    return (np.abs(A/R)**2.4+np.abs(B/S)**2.4)**(1/2.4)
def trace(sequence,step=.85):
    points=np.array(sequence)
    dist=np.r_[0,np.cumsum(np.linalg.norm(np.diff(points[:,:2],axis=0),axis=-1))]
    a=np.arange(0,dist[-1],step)
    return CubicSpline(dist,points[:,:2],axis=0)(a),PchipInterpolator(dist,points[:,2])(a)
N140,N74,N38,N17,N8,N4=[field(f) for f in (140,74,38,17,8,4)]
U=x+N74*16+N38*6+N17*3.1+N8*1.35+.67*N4
V=z+field(97)*14+field(43)*6+field(17)*3+field(8)*1.24+.56*field(4)
# Wind-scoured horseshoe escarpment. Ridges and aprons are asymmetric.
H=29.0+N140*6.4+N74*3.13+N38*1.24
for points,width,power,roughness in [
    ([(697,147,123),(790,134,126),(889,177,106),(946,212,83),(1060,302,53)],215,1.15,.42),
    ([(889,-477,116),(1038,-565,166),(1130,-558,211),(1201,-576,202),(1371,-527,149),(1561,-453,203),(1690,-344,174)],226,.88,1.08),
    ([(866,-245,33),(1042,-218,57),(1107,-226,72),(1200,-268,93),(1294,-319,110),(1370,-398,156),(1500,-414,203)],135,1.22,.55),
    ([(1690,-299,165),(1625,-201,138),(1582,-133,151),(1576,-26,119),(1648,81,114),(1741,131,108)],147,.91,.94),
    ([(668,546,104),(830,548,86),(967,478,76),(1111,504,97),(1252,542,89),(1337,610,137),(1580,667,114),(1715,554,117)],213,1.08,.8),
    ([(960,102,52),(1011,11,53),(1055,-69,47),(1127,-94,44),(1250,-80,39)],168,1.4,.28)
]:
    xy,heights=trace(points)
    dd,ii=cKDTree(xy).query(np.stack((U,V),-1))
    w=ss(1.0,0.0,dd/width)**power
    ledges=roughness*np.maximum(0,(6.4*N38+3.1*N17+1.6*N8))
    top=heights[ii]+ledges
    H=np.maximum(H,mix(27+2.31*N74,top,w))
# Rock ribs and a series of smaller hanging valleys.
for X,Z,R,S,Y,edge,a in [
    (781,75,132,161,131,22,12),(794,274,101,63,89,13,-24),
    (893,52,115,93,97,17,19),(826,-79,74,43,83,10,-16),
    (842,-477,96,80,127,13,16),(927,-538,116,112,159,12,-32),
    (1118,-561,157,83,214,21,21),(1010,-559,64,69,199,9,17),
    (1166,-574,91,46,242,14,-20),(1285,-624,115,73,203,19,12),
    (1453,-631,151,72,187,19,22),(1554,-495,139,112,204,21,39),
    (1488,-418,89,91,225,12,16),(1544,-378,65,57,191,13,56),
    (1512,-291,100,54,143,12,11),(1621,-151,97,130,158,13,22),
    (1597,38,118,101,116,12,28),(1575,74,81,65,138,10,17),
    (1220,-174,57,109,66,8,-11),(1196,-81,55,50,53,8,16),
    (1006,-203,94,58,57,10,-15),(979,-54,41,98,63,16,19),
    (1324,125,49,89,57,9,23),(1264,98,62,47,51,8,12),
    (1357,374,60,78,62,11,-21),(1654,451,94,102,117,11,-16),
    (1443,629,164,92,111,10,-6),(1331,614,122,98,136,18,58),
    (1233,544,76,70,105,14,14),(1098,509,114,94,102,12,26),
    (868,530,113,83,97,13,-19),(738,547,88,85,91,18,11),
    (1065,107,63,55,59,11,-32)
]:
    radius=oval(X,Z,R,S,a)
    depth=(1-radius)*min(R,S)
    apron=ss(-edge*2.3,edge*.7,depth)
    cap=ss(-edge*.45,edge*.5,depth)
    strength=.37*apron+.63*cap
    top=Y+N74*1.6+N38*1.74+.68*N17+(1.-cap)*(1.8*N8+1.4*N4)
    H=np.maximum(H,mix(H,top,strength))
# A glacial tarn with a constrained outlet and meandering needle-leaf gorge.
zp=[-238,-184,-130,-65,-16,48,105,147,189,218,252,286,328,374,433,487,548,588]
xp=[1320,1322,1364,1386,1371,1388,1420,1427,1413,1409,1417,1433,1468,1485,1470,1497,1516,1494]
wp=[0,24,39,69,85,66,37,19,12,10,12,10,13,22,43,54,24,0]
C=CubicSpline(zp,xp,bc_type='natural')(np.clip(z,zp[0],zp[-1]))
W=PchipInterpolator(zp,wp)(np.clip(z,zp[0],zp[-1]))
shore=abs(x-C)-W+N8*.9+N17*1.82+N4*.37+np.maximum(0.,np.maximum(z-zp[-1],zp[0]-z))*.82
H=mix(12+np.clip(.22*shore,-7.3,8.0),H,ss(3.,67.+N38*5,shore))
H+=ss(0.,7.,H-12)*(.24*N8+.085*N4)
# Blend the V1 lip with matching first-order slope, then erase residual vertical
# striping. The seam itself is copied bit for bit at the end of the bake.
r=x-704.
edge=core[:,-1,0:1].astype(float)
grad=np.clip((core[:,-1,0:1]-core[:,-2,0:1])/2.75,-1.7,1.7)
ruling=mix(edge,gaussian_filter(edge,sigma=(3.2,0)),ss(0.,29.,r))+grad*r*np.exp(-r/6.1)
ease=ss(0.,47.+N17*4.,r)
H=mix(ruling,H,ease)
# Minimise sudden elevation changes over the two approaches and the footbridge.
routes=[
    [(704,-242,16.),(768,-243,21),(810,-225,26),(864,-190,33),(924,-206,38),(983,-191,47),(1036,-157,48),(1100,-146,45)],
    [(704,132,float(edge[304,0])),(758,134,130),(808,161,126),(855,193,111),(915,234,86),(978,272,68),(1067,238,56),(1140,183,40),(1234,172,32),(1289,219,32),(1340,233,27),(1380,252,22)],
    [(1100,-146,45),(1155,-113,43),(1172,-17,37),(1134,76,41),(1140,183,40)],
    [(1380,252,22),(1394,274,20),(1415,286,12.6),(1423,286,11.92),(1443,286,11.92),(1450,286,13.2),(1501,282,34),(1550,288,40),(1604,247,53)],
    [(1100,-146,45),(1172,-210,62),(1245,-258,89),(1300,-317,106),(1374,-359,128),(1388,-433,153),(1441,-488,180),(1517,-511,201),(1550,-466,217),(1531,-423,224),(1480,-415,227)],
    [(1020,-317,65),(1081,-330,74),(1144,-310,81),(1220,-303,91),(1300,-317,106)]
]
paths=np.zeros_like(H)
road_d=np.full_like(H,1e3)
for j,route in enumerate(routes):
    xy,ys=trace(route,.38)
    dd,ii=cKDTree(xy).query(np.stack((x,z),-1))
    top=ys[ii]+.019*np.minimum(dd,6)+.041*N8
    amount=ss(36. if j<5 else 64.,6.,dd)*ss(0.,8.,r)
    H=mix(H,top,amount)
    paths=np.maximum(paths,ss((4.6 if j<5 else 2.7),.38,dd+.22*N4))
    road_d=np.minimum(road_d,dd)
for X,Z,R,Y in [(1100,-146,24,45),(1380,252,16,22),(1480,-415,21,227)]:
    D=np.hypot(x-X,z-Z)
    H=mix(H,Y,ss(R+20,R+4,D))
    paths*=ss(R-8,R+3,D)
# Mature wet-basin stands versus high, wind-burnt ridges and open stream banks.
moisture=np.exp(-(((x-1120.)/409.)**2+((z+14.)/396.)**2))
density=sat(.26+moisture*.86+N74*.079+N38*.113+N17*.087+N8*.043)
density*=ss(2.4,10.,road_d)*ss(12.6,17.,H)*(1.-ss(100,190,H)*.92)
density*=1-ss(432,658,np.abs(z))*.69
density*=1.-.84*ss(76,29,np.abs(z+317+.062*(x-1220)))*ss(982,1100,x)
density*=1.-ss(1632,1716,x)*.58
mottle=sat(.53+N140*.084+N74*.067+N38*.087+N17*.045+.033*N8)
density=mix(core[:,-1,2:3],density,ss(0.,19.,r))
mottle=mix(core[:,-1,3:4],mottle,ss(0.,31.,r))
data=np.array(np.stack([H,paths,density,mottle],-1),dtype='<f')
data[:,0,:]=core[:,-1,:]
assert np.isfinite(data).all()
with tempfile.TemporaryDirectory() as td:
    raw=Path(td)/'east.bin'
    data.tofile(raw)
    run_gd('''    var img=Image.create_from_data(369,513,false,Image.FORMAT_RGBAF,FileAccess.get_file_as_bytes("%s"))
    quit(ResourceSaver.save(img,"res://assets/terrain/east.res",ResourceSaver.FLAG_COMPRESS))
''' %raw.as_posix())
print("East: 368×512 cells, y %.2f..%.2f"%(H.min(),H.max()))
