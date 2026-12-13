"""Rebake the surface velocity field used by the river and spatial sound.
Run from the Godot project root: python assets/terrain/source/flow.py
Requires NumPy, SciPy, Godot 4.7 on PATH. The game uses the two native resources
flow.res + breeze.webp and has no runtime Python requirement. All units are metres.

This is a steady, depth-weighted potential-flow approximation, not a time-
dependent fluid simulation. Sources at both spillways and the channel heads
feed the northern and eastern lakes. The two stone fords are porous for this
solve only; the rendered shore, collision, and real water levels are unchanged.
"""
from pathlib import Path
import tempfile
import subprocess
import numpy as np
from scipy import sparse
from scipy.ndimage import gaussian_filter, label
from scipy.sparse.linalg import spsolve

ROOT = Path(__file__).resolve().parents[3]
STEP = 2.75
SEA = 12.
VELOCITY_QUANTUM = .02


def godot(folder, src):
    script = folder / 'flow.gd'
    script.write_text('extends SceneTree\nfunc _initialize():\n' + src, encoding='utf8')
    subprocess.run(['godot', '--headless', '--path', str(ROOT), '--script', str(script)], check=True)


def field(folder):
    tmp = folder / 'field.raw'
    godot(folder, f'''    var a: Image = load("res://assets/terrain/shelves.res")
    var b: Image = load("res://assets/terrain/east.res")
    assert(a.get_width()==513 and b.get_width()==369)
    var output=FileAccess.open("{tmp.as_posix()}",FileAccess.WRITE)
    output.store_buffer(a.get_data())
    output.store_buffer(b.get_data())
    output.close()
    quit()
''')
    raw = np.fromfile(tmp, '<f4').astype(float)
    west = raw[:514*513*4].reshape((514,513,4))[:-1,:,0]
    east = raw[514*513*4:].reshape((513,369,4))[:,1:,0]
    return np.hstack((west, east))


def solve(heights):
    nz, nx = heights.shape
    x, z = np.meshgrid(np.arange(nx)*STEP-704.,np.arange(nz)*STEP-704.)
    d = SEA-np.asarray(heights, dtype=np.float64)
    ford = ((np.abs(z+150.)<21.) & (np.abs(x+47.)<27.)) | ((np.abs(z-286.)<23.) & (np.abs(x-1433.)<21.))
    # A small subsurface conductance through the two fords avoids ice-like
    # dead ends on either side of the stones. Never raise the physical water.
    mask = (d>0.) | (ford & (d>-.19))
    labels, _ = label(mask)
    channel = labels[0,round((-338.+704.)/STEP)]
    eastern = labels[round((-16.+704.)/STEP),round((1371.+704.)/STEP)]
    assert channel != 0 and eastern != 0 and channel != eastern
    assert labels[-1,round((296.+704.)/STEP)] == channel
    assert labels[round((533.+704.)/STEP),round((1500.+704.)/STEP)] == eastern
    velocity = np.zeros((nz,nx,2))
    for mode in (channel, eastern):
        live = labels == mode
        ij = np.column_stack(np.where(live))
        idx = np.full(live.shape, -1, dtype=int)
        idx[live] = np.arange(len(ij))
        height = np.maximum(.25, d[live])
        X, Z = x[live], z[live]
        def spring(q,x0,z0,width):
            w = np.exp(-.5*((X-x0)**2 + (Z-z0)**2)/width**2)*height
            return q*w/w.sum()
        def boundary(q,edge):
            w = (Z==edge)*height
            return q*w/w.sum()
        if mode == channel:
            source = (boundary(72.,704.) + spring(26.,154.,-91.6,4.2)
                      + spring(11.,-187.,-251.7,2.4) + boundary(-109.,-704.))
        else:
            source = spring(35.,1324.,-185.,13.) + spring(-35.,1503.,530.,19.)
        assert abs(source.sum()) < 1.e-9

        # No-flow side walls. Cardinal and diagonal links reduce grid bias.
        entries = []
        for dz,dx in ((0,1),(1,0),(1,1),(1,-1)):
            a = np.flatnonzero((ij[:,0]+dz<nz) & (ij[:,1]+dx>=0) & (ij[:,1]+dx<nx))
            b = idx[ij[a,0]+dz,ij[a,1]+dx]
            valid = b>=0
            if dz and dx:
                valid &= (live[ij[a,0]+dz,ij[a,1]] | live[ij[a,0],ij[a,1]+dx])
            a,b = a[valid],b[valid]
            conductance = (2.*height[a]*height[b]/(height[a]+height[b]))**1.25
            conductance *= (1./6. if dz and dx else 2./3.)
            entries.append((a,b,conductance,dx,dz))
        r = np.concatenate([a for a,*_ in entries])
        c = np.concatenate([b for _,b,*_ in entries])
        w = np.concatenate([v for _,_,v,*_ in entries])
        graph = sparse.csr_matrix((w,(r,c)),shape=(len(ij),len(ij)))
        graph = graph+graph.T
        laplace = sparse.diags(graph.sum(axis=1).A.ravel())-graph
        potential = np.r_[0.,spsolve(laplace[1:,1:],source[1:])]
        assert np.max(np.abs(laplace@potential-source))<1.e-7
        # Integrate each edge discharge per unit channel section onto vertices.
        v = np.zeros((len(ij),2))
        for a,b,w,dx,dz in entries:
            q = w*(potential[a]-potential[b])/(2.*STEP)
            delta = q[:,None]*np.array([dx,dz])
            v[a]+=delta
            v[b]+=delta
        v /= np.maximum(.52,height[:,None])**.89
        raw = np.zeros((nz,nx,2))
        raw[live]=v
        # Smooth only over moving sites; do not infer flow across dry ridges.
        v = (gaussian_filter(raw,(.58,.58,0))[live]/
             gaussian_filter(live.astype(float),.58)[live,None])
        speed = np.linalg.norm(v,axis=1)
        v *= (2.43*np.tanh(speed/2.43)/np.maximum(1.e-8,speed))[:,None]
        v *= np.clip(.49+.76*height,0.,1.)[:,None]
        velocity[live] = v

    # Signed, exact zero. Grey (128,128) across all dry and enclosed water.
    encoded = np.rint(velocity/VELOCITY_QUANTUM).astype(int)+128
    assert np.min(encoded) >= 0 and np.max(encoded) <= 255
    return encoded.astype(np.uint8)


def breeze():
    """A repeatable wind-wave spectrum, sampled in two drifting scales in-game.
    The two slope channels, height and curvature describe the *same* surface.
    This is scalar data, not a colour image. Generate mip levels in Godot.
    """
    n=256
    rng=np.random.default_rng(20261213)
    kx,kz=np.meshgrid(np.fft.rfftfreq(n)*n,np.fft.fftfreq(n)*n)
    size=np.maximum(1.e-6,np.hypot(kx,kz))
    direction=(.44*kx+.898*kz)/size
    spread=.08+.51*direction**2+.83*direction**8
    # A broad band around 13–38 crests per tile, with
    # an independent, narrower short cross-chop at ~65.
    long=np.exp(-.5*(np.log(size/15.5)/.638)**2)
    short=np.exp(-.5*(np.log(size/57.)/.333)**2)
    expanse=np.exp(-(size/101.)**7)
    spec=((long*spread+.197*short)*expanse)/size**1.72
    wave=np.fft.rfft2(rng.standard_normal((n,n)))*spec
    wave[0,0]=0
    def band(s):
        v=np.fft.irfft2(s)
        return v/v.std()
    channels = [band(wave*kx*1j),band(wave*kz*1j),band(wave),band(wave*size**2)]
    rgba=np.stack(channels,-1)
    return np.clip(np.rint(128.+40.*rgba),0,255).astype(np.uint8)


def bake():
    with tempfile.TemporaryDirectory() as td:
        folder = Path(td)
        data = solve(field(folder))
        assert data.shape==(513,881,2)
        tmp = folder / 'velocities.raw'
        data.tofile(tmp)
        godot(folder, f'''    var img=Image.create_from_data(881,513,false,Image.FORMAT_RG8,FileAccess.get_file_as_bytes("{tmp.as_posix()}"))
    quit(ResourceSaver.save(img,"res://assets/terrain/flow.res",ResourceSaver.FLAG_COMPRESS))
''')
        print('Flow: %s nonzero vertices'%np.any(data!=128,axis=2).sum())
        tex = breeze()
        tex.tofile(tmp)
        godot(folder, f'''    var img=Image.create_from_data(256,256,false,Image.FORMAT_RGBA8,FileAccess.get_file_as_bytes("{tmp.as_posix()}"))
    # Keep the supplied .webp.import: the type is Image, not Texture2D.
    quit(img.save_webp("res://assets/terrain/breeze.webp",false))
''')
        print('Breeze: slope X/Z, crest and curvature, RGBA8')


if __name__ == '__main__':
    bake()
