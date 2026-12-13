"""Живая долина: original stereo environmental and peregrine sound library.
Run using Python 3 + NumPy + SciPy + FFmpeg with libvorbis. No input media.
Each asset has its own seed; tiny artist revisions do not disturb other stems.
"""
from pathlib import Path
import zlib, subprocess
import numpy as np
from scipy.signal import butter, sosfilt, fftconvolve
from scipy.ndimage import uniform_filter1d

ROOT = Path(__file__).resolve().parents[1]
F = 44100
PI = np.pi
TAU = 2*PI


def time(sec):
    return np.arange(round(sec*F))/F


def begin(name, sec):
    global rng, U, R, track
    track = name
    rng = np.random.default_rng(zlib.crc32(('river-flight-41/'+name).encode()))
    U, R = rng.uniform, rng.normal
    return time(sec)


def sig(x):
    return x / max(float(np.sqrt(np.mean(x*x))), 1e-10)


def filter_(x, low, high, order=2):
    if not low:
        rule, freq = 'lowpass', high
    elif not high:
        rule, freq = 'highpass', low
    else:
        rule, freq = 'bandpass', (low, high)
    return sosfilt(butter(order, freq, btype=rule, fs=F, output='sos'), x, axis=-1)


def noise(t, low, high, order=2):
    return sig(filter_(R(size=len(t)+8192),low,high,order)[8192:])


def mist(t, low, high, spread=.66, order=2):
    m = noise(t,low,high,order)
    s = spread*noise(t,low,high,order)
    return np.stack((m+s,m-s))/np.sqrt(1+spread*spread)


def tone(freq):
    return np.sin((TAU/F)*np.cumsum(freq))


def wind(t, period):
    # A non-repeating, smooth launch of adjacent eddies under the main gust.
    rms = np.zeros_like(t)
    for partial, level in zip([1.,.51,.272,.139,.057,.032],[.92,.56,.37,.31,.16,.12]):
        rms += level * np.sin(TAU*t/period/partial*U(.76,1.34)+U(0,TAU))
    return .5 + .5*np.tanh(rms)


def pulse(t, up, down):
    return -np.expm1(-t/up)*np.exp(-t/down)


def bell(t, centre, left, right=0.):
    return np.exp(-((t-centre)/np.where(t<=centre,left,right or left))**2)


def gain_pan(pos):
    pos = min(1.,max(-1.,pos))
    return np.sqrt(np.array([[1.-pos],[1.+pos]]))


def tap(x, y, sec, pan=0.):
    off = round(sec*F)
    end = min(x.shape[1], off+len(y))
    if end > off:
        x[:, off:end] += gain_pan(pan)*y[:end-off]


def ambience(x, sec=.48, dry=.87, ant=.028, depth=.76):
    # Irregular short early bank reflections; two sparse, independent tails.
    t = time(sec)
    wet = x.copy()
    src = filter_(x.mean(axis=0),220,5800,1)
    for c in range(2):
        taps = np.exp(-6.3*t/sec) * R(size=len(t)) * np.minimum(1.,np.maximum(0,(t-ant)*24))
        taps *= (1.-dry)*depth/(np.linalg.norm(taps)+1.e-10)
        for i,de in enumerate([.033,.061,.092,.153,.213,.271]):
            j = round((de*depth+U(-.008,.008))*F)
            if 0 < j < len(t):
                taps[j] += (1-dry)*U(.69,1.22)/np.sqrt(i+1)
        wet[c] += fftconvolve(src,taps,'full')[:x.shape[1]]
    return wet


def save(x, loop=False, rms=-17.7, peak=-4.5, quality=None, limit=False):
    assert np.all(np.isfinite(x)) and np.max(np.abs(x)) > 1e-8, track
    x = filter_(x,34,15200,2)
    if loop:
        # Equal-energy overlap, cut on a locally quiet sample. Each start
        # follows the last sample with neither a duplicated frame nor a gap.
        overlap = round(F*1.72)
        a = np.linspace(0,PI/2,overlap)
        x[:, :overlap] = np.sin(a)*x[:, :overlap]+np.cos(a)*x[:, -overlap:]
        x = x[:, :-overlap]
        local = np.sqrt(np.mean(x*x,axis=0))
        hop = 1808
        rms24 = uniform_filter1d(local*local,hop,mode='wrap')
        seam = np.abs(np.roll(rms24,-hop//2)-np.roll(rms24,hop//2))/rms24.clip(1.e-12)
        rate = np.max(np.abs(x-np.roll(x,1,axis=1)),axis=0)
        cost = rate/np.std(x) + .4*local/np.std(x)+seam
        offset = int(np.argmin(cost[hop:3*F]))+hop
        x = np.roll(x,-offset,axis=1)
    else:
        n = min(len(x[0])//8, round(.026*F))
        x[:, -n:] *= np.cos(np.linspace(0,PI/2,n))**2
        x[:, :88] *= np.sin(np.linspace(0, PI/2, 88))**2
    if limit:
        x = np.tanh(sig(x)/4.3)
    x = sig(x) * 10**(rms/20)
    x *= min(1., 10**(peak/20)/np.max(np.abs(x)))
    if quality is None:
        quality = 3.2 if loop else 5.3
    target = ROOT/(track+'.ogg')
    subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-f','f32le',
                    '-ar',str(F),'-ac','2','-i','pipe:0','-c:a','libvorbis','-q:a',str(quality),
                    '-metadata','title=Seven Winds / River flight / '+track, str(target)],
                   input=x.T.astype('<f4').tobytes(),check=True)
    print(f'{track:14s} {x.shape[1]/F:6.3f}s  {10*np.log10(np.mean(x*x)):6.2f} dBr  {target.stat().st_size/1000:6.1f} kB',flush=True)


def grains(x, n, low, high, tau, up=.00045, pitch=.094, seed_noise=.21, local=None):
    """Trains of variable-size entrained bubbles; pressure rises as each
    bubble contracts. Spatially clustered, with soft friction at the lip."""
    total = x.shape[1]/F
    start, end, side, width = local if local else (0,total,0.,.94)
    hz = np.exp(U(np.log(low),np.log(high),n))
    groups = int(max(1, n/17))
    taps = U(start,end,groups)
    pos = U(-.72,.72,groups)
    for i,f in enumerate(hz):
        k = rng.integers(groups)
        offset = U(start,end) if i%4==0 else np.clip(taps[k]+R()*min(.054,(end-start)*.19),start,end)
        pan = side+width*np.clip(pos[k]+R()*.29,-1,1)
        decay = tau*(np.sqrt(low*high)/f)**.64*U(.42,1.35)
        e = time(max(.002,5.7*decay))
        f0 = U(0.,pitch)
        y = np.sin(TAU*f*(e+.5*f0*e*e/decay))
        y += seed_noise*R(size=len(e))
        y *= pulse(e,up,decay)
        tap(x,y*U(.18,1.)**1.4,offset,pan)


def liquid():
    # Quiet bight: broad surface, lapping stones and distinct, breathing sets.
    t = begin('water', 15.69)
    tide = wind(t,4.2)
    surf = mist(t,145,490,.51)*(.15+.11*tide)
    surf += mist(t,430,2080,.74)*(.095+.084*tide)
    surf += mist(t,1800,6800,.82)*(.034+.048*wind(t,1.27))
    taps = np.zeros_like(surf)
    grains(taps,2100,283,2230,.012,.0009)
    for i in range(31):
        pos,sec = U(-.72,.72),U(0,t[-1])
        dur = U(.16,.88)
        e = time(dur)
        blow = noise(e,510,3380)*pulse(e,.055*dur,.32*dur)
        blow += .25*noise(e,720,5100)*bell(e,dur*.45,dur*.16)
        tap(surf,blow*U(.08,.27),sec,pos)
        grains(taps,rng.integers(16,54),390,3320,.008,local=(sec,sec+dur,pos,.26))
    save(surf+.166*sig(taps),loop=True,rms=-18.7,limit=True)
    # A swift thin overfall eddies in opposite directions from the main bed.
    t = begin('riffle',11.61)
    h = wind(t,1.17)
    x = mist(t,293,846,.39)*(.45+.24*wind(t,2.4))
    x += mist(t,806,2513,.78)*(.26+.21*h)
    x += mist(t,2250,6340,.85)*(.18+.21*wind(t,.85))
    y = np.zeros_like(x)
    grains(y,8100,575,2710,.0069,.00045,.059,.17)
    grains(y,1570,309,840,.013,.0007,.12,.17)
    save((x+.48*sig(y))*(.71+.28*wind(t,3.8)),loop=True,rms=-18.6,limit=True)
    # The long column: slow wave fronts of air and the low oscillation of
    # a submerged cavity, distinct from the white close impact (spume).
    t = begin('falls',14.11)
    r = wind(t,4.47)
    a = (.36+.145*r)*mist(t,43,123,.18,3)+(.55+.19*wind(t,2.08))*mist(t,118,362,.39)
    a += .23*mist(t,331,620,.58)
    a += (.19+.13*r)*mist(t,600,1540,.76)
    a += (.145+.091*wind(t,.82))*mist(t,1420,3900,.88)
    a += .064*mist(t,2950,6870,.91)
    a += .144*mist(t,64,76,.38,4)*wind(t,2.62)
    save(ambience(a,sec=.72),loop=True,rms=-17.2,limit=True)
    t = begin('spume',10.69)
    x = (.36+.19*wind(t,1.32))*mist(t,660,1680,.43)
    x += (.41+.22*wind(t,.72))*mist(t,1580,4150,.83)
    x += (.25+.15*wind(t,.57))*mist(t,4000,9670,.89)
    y = np.zeros_like(x)
    grains(y,11480,730,4800,.0036,.00029,.16,.62)
    save(x+.39*sig(y),loop=True,rms=-19.5,limit=True)
    # Twin spray ribbons pass the listener at grazing height.
    t = begin('wake',8.55)
    x = (.16+.12*wind(t,.52))*mist(t,312,1240,.76)
    x += (.12+.15*wind(t,.81))*mist(t,1080,4150,.87)
    x += .084*mist(t,3200,8180,.91)
    for i in range(69):
        dur = U(.041,.35)
        e = time(dur)
        y = noise(e,860,6820)*bell(e,.27*dur,.17*dur,.39*dur)
        tap(x,U(.096,.37)*y,U(0,t[-1]),U(.49,.83)*(-1)**i)
    y = np.zeros_like(x)
    grains(y,2870,420,3680,.0073,.00038,.14,.53)
    save(x+.192*sig(y),loop=True,rms=-18.5,limit=True)
    t = begin('splash',1.31)
    x = .86*mist(t,153,637,.46)*pulse(t,.016,.119)
    x += .45*mist(t,480,2640,.69)*pulse(t,.026,.162)
    x += .27*mist(t,2280,6280,.84)*pulse(t,.061,.233)
    y = np.zeros_like(x)
    grains(y,313,328,1849,.013,.00042,.09,.19)
    grains(y,842,1012,5600,.0056,.00031,.17,.55)
    x += .17*sig(y)*pulse(t,.012,.31)
    save(ambience(x,.46),rms=-20.2,peak=-3.9)


def draught():
    # Four wind colours: landscape, speed, banked quills, rising current.
    t = begin('air',18.75)
    g = wind(t,10.96)
    a = (.44+.34*g)*mist(t,48,143,.27,3)
    a += (.28+.24*wind(t,5.32))*mist(t,126,353,.55)
    a += (.08+.105*g)*mist(t,307,990,.73)
    a += (.033+.05*wind(t,3.45))*mist(t,845,4030,.83)
    a += .031*wind(t,2.12)*mist(t,2680,6300,.9)
    a += .10*wind(t,3.47)*mist(t,235,291,.56,4)
    save(a,loop=True,rms=-17.1,limit=True)
    t = begin('slip', 13.42)
    a = (.44+.27*wind(t,2.8))*mist(t,82,308,.34)
    a += (.22+.19*wind(t,.96))*mist(t,263,826,.63)
    a += (.12+.20*wind(t,2.1))*mist(t,729,1960,.74)
    a += (.049+.06*wind(t,1.27))*mist(t,1600,7370,.79)
    for line, width in [(370,66),(684,83),(978,110),(1456,172)]:
        rising = wind(t,U(1.7,3.6))
        drift = rising*noise(t,line,line+width,3)+(1-rising)*noise(t,line-width,line,3)
        a += gain_pan(U(-.43,.43))*(.04+wind(t,U(1.1,2.2))*.087)*drift*(370/line)**.6
    save(a,loop=True,rms=-17.4,limit=True)
    t = begin('vane',9.39)
    a = .16*mist(t,480,1210,.67)+.10*mist(t,1230,6200,.93)
    for line, width in [(815,87),(1350,104),(1694,137),(2430,236)]:
        motion = wind(t,U(.53,1.41))
        drift = motion*noise(t,line,line+width,4)+(1-motion)*noise(t,line-width,line,4)
        brush = (.094+.133*wind(t,U(.71,1.66)))*drift*(815/line)**.5
        a += gain_pan(U(-.83,.83))*brush
    for _ in range(46):
        dur = U(.04,.31)
        e = time(dur)
        k = U(34.,71.)
        r = (1+.31*np.sin(TAU*k*e+3.1*np.sin(23*e)))
        tap(a, .23*noise(e,1160,6580)*r*np.sin(PI*e/dur)**1.92, U(0,t[-1]), U(-.87,.87))
    save(a,loop=True,rms=-19.7,limit=True)
    t = begin('thermal',14.46)
    a = (.36+.32*wind(t,2.59))*mist(t,126,363,.41)
    a += (.29+.16*wind(t,2.19))*mist(t,353,990,.67)
    a += (.072+.109*wind(t,1.48))*mist(t,1290,5360,.88)
    for k,(line,width) in enumerate([(444,65),(611,74),(902,125),(1148,181)]):
        lift = wind(t,U(1.2,2.9))
        r = np.sin(TAU*t/U(2.1,4.2)+U(0,TAU))*.72
        sweep = lift*noise(t,line,line+width,4)+(1-lift)*noise(t,line-width,line,4)
        a += (.23-.032*k)*(.24+.78*wind(t,1.85))*sweep*np.stack((np.sqrt(1.-r),np.sqrt(1.+r)))
    save(a,loop=True,rms=-18.8,limit=True)


def woodlands():
    t = begin('leaves',17.01)
    gust = wind(t,5.1)
    layer = mist(t,237,710,.63)*(.24+.20*gust)
    layer += mist(t,710,2650,.74)*(.14+.24*gust**1.25)
    layer += mist(t,2380,6680,.95)*(.067+.13*wind(t,2.1))
    # Overlapping neighbouring branches move together; each cluster has
    # a distinct cross-stereo speed, density and high-frequency colour.
    blades = noise(t,1810,9630,3)
    broad = noise(t,770,3500,2)
    for i in range(157):
        start, span, pan = U(.05,t[-1]),U(.11,.81),U(-.85,.85)
        gust_amp = U(.16,.71)
        for j in range(rng.integers(3,19)):
            delay = U(0,span)
            e = time(U(.014,.092))
            first = rng.integers(0,len(t)-len(e))
            band = blades if j%3 else broad
            leaf = band[first:first+len(e)]*np.maximum(0.,np.sin(PI*e/e[-1]))**2
            tap(layer,leaf*U(.31,1.3)*gust_amp,start+delay,pan*.89+.19*(delay/span-.5))
    # A few transposed wood resonances give a bough against the softer tree mass.
    for i in range(14):
        begin_t = U(.3,t[-1]-.65)
        e = time(U(.11,.59))
        bend = U(165,472)
        twig = (noise(e,bend,bend*1.13,4)+.45*noise(e,bend*2.4,bend*2.61,4))
        twig *= np.maximum(0.,np.sin(PI*e/e[-1]))**1.76*(.55+.45*np.sin(TAU*e*U(16,36)))
        tap(layer,twig*U(.036,.16),begin_t,U(-.8,.8))
    save(layer,loop=True,rms=-20.8,limit=True)
    t = begin('dusk',16.28)
    layer = .031*mist(t,721,4560,.98)
    for k in range(10):
        start, pitch, side = U(.0,3.8),U(2450,4750),U(-.81,.81)
        phase, strength = U(.1,TAU),U(.041,.176)
        while start < t[-1]:
            e = time(U(.21,1.43))
            contour = (.5+.5*np.sin(TAU*e*U(13,37)+phase+.43*np.sin(17*e)))**4
            drift = tone(pitch+20*np.sin(36*e+phase)+U(-67,46)*e)
            tap(layer,strength*contour*drift*np.maximum(0.,np.sin(PI*e/e[-1]))**1.65,start,side)
            start += U(.54,4.87)
    save(layer,loop=True,rms=-23.1,limit=True)
    t = begin('brush',.93)
    layer = (.34*mist(t,230,1270,.61)+.14*mist(t,1320,7180,.83))*bell(t,.23,.112,.187)
    for i in range(67):
        e = time(U(.021,.164))
        sec = U(.061,.546)
        flutter = (1+.28*np.sin(TAU*e*U(31,83))) * np.maximum(0.,np.sin(PI*e/e[-1]))**2
        y = noise(e,U(470,2170),U(2840,6600))*flutter*U(.036,.31)
        tap(layer,y,sec,U(-.79,.79))
    save(ambience(layer,.31,.93),rms=-21.8)


def small_calls():
    # An original collection of distant non-player wildlife gestures. The
    # first harmonic traces the syrinx; the outer air splits on top notes.
    calls = {
        'call_0': [(0,.201,1830,2400,170,.82),(.277,.157,2570,2030,110,.63),
                   (.576,.241,1950,2410,476,.73),(.899,.109,2090,1734,131,.51)],
        'call_1': [(0,.337,1420,1940,223,.77),(.387,.088,1801,1450,156,.67),
                   (.553,.181,1820,1710,185,.61),(.997,.107,1540,1310,133,.49)],
        'swift_0': [(.03,.307,2689,4440,314,.80),(.331,.213,4121,2954,357,.69),
                    (.67,.175,2960,4370,399,.58)],
        'swift_1': [(0,.243,3240,3860,415,.91),(.25,.32,3980,2360,143,.67),
                    (.718,.118,3080,3930,265,.56),(.847,.205,4100,2781,218,.47)],
        'marsh': [(0,.134,642,894,124,1.),(.167,.146,711,1080,171,.6),
                  (.58,.173,704,791,91,.83),(.766,.149,702,907,116,.61)],
        'nightbird': [(0,.358,461,528,45,.8),(.631,.12,520,550,31,.7),
                      (.811,.61,443,407,74,.98)]
    }
    for label, notes in calls.items():
        t = begin(label,notes[-1][0]+notes[-1][1]+.51)
        layer = np.zeros((2,len(t)))
        swift = label.startswith('swift')
        for start,duration,first,last,swell,strength in notes:
            e = time(duration)
            y = e/duration
            shape = np.sin(PI*y)
            f = first+(last-first)*y+swell*shape
            wobble = 37 if swift else 10 if label in ['marsh','nightbird'] else 23
            f += wobble*(np.sin(y*17+U(.1,.8))+.62*noise(e,23,87))
            fundamental = tone(f)
            harmonics = .057*tone(f*2.003)+.023*tone(f*3.007)
            air = noise(e,first*.77,last*1.62)*(.085 if swift else .052)
            if swift:
                flutter = (.8+.2*np.sin(TAU*e*U(37.,53.)+.72*np.sin(113.*e)))
                wave = (fundamental+harmonics+air)*flutter*shape**1.36
            elif label=='marsh':
                trill = (.56+.44*np.sin(TAU*e*U(29.,41.)+.22*np.sin(23.*e)))**2
                wave = (.69*fundamental+.21*tone(2.07*f)+.10*tone(3.01*f)+air)*trill*shape**.96
            else:
                wave = (fundamental+harmonics+air)*shape**1.38
            tap(layer, strength*wave, start, U(-.10,.10))
        if swift:
            layer += .015*mist(t,960,7240,.65)*bell(t,.33,.2,.29)
        save(ambience(layer,sec=.68,dry=.78,depth=1.34),rms=-21.7 if not swift else -22.4)


def falcon():
    # Downstroke: pressure under both wings, flutter lifting the trailing
    # edge, followed by a much weaker recovery brush. Motion phase ~50ms.
    for i,length in enumerate([.191,.185,.199]):
        t = begin('wing_'+str(i),length)
        stamp = [.046,.045,.047][i]
        press = .81*mist(t,92,286,.32,3)*bell(t,stamp,.024,.036)
        press += .35*mist(t,296,701,.57)*bell(t,stamp-.003,.016,.047)
        press += .118*mist(t,743,3610,.78)*bell(t,stamp+.005,.022,.021)
        texture = np.zeros_like(press)
        for side in (-1,1):
            start = U(.026,.049)
            for k in range(9):
                e = time(U(.012,.036))
                y = noise(e,990+107*k,4830+113*k,2)*np.maximum(0.,np.sin(PI*e/e[-1]))**2
                tap(texture,y*U(.024,.116),start+.0033*k,side*U(.29,.72))
        press += (.12*mist(t,133,741,.47)+.067*mist(t,1780,5400,.78))*bell(t,.113,.017,.024)
        save(press+texture, rms=-20.7, peak=-4.25, limit=True)
    t = begin('splay', .62)
    x = (.49*mist(t,116,611,.32)+.33*mist(t,565,1660,.56))*bell(t,.123,.082,.14)
    x += .144*mist(t,1190,4810,.71)*bell(t,.18,.11,.18)
    for k in range(16):
        e = time(U(.036,.117))
        remex = np.maximum(0.,np.sin(PI*e/e[-1]))**1.7*noise(e,810,4120)*U(.046,.22)
        tap(x,remex,.042+.008*k+R()*.002,.54*(-1)**k)
    save(x,rms=-20.8,limit=True)
    t = begin('contact',.511)
    x = (.31*mist(t,148,540,.29)+.15*mist(t,760,3180,.56))*pulse(t,.009,.071)
    for i,at in enumerate([.009,.024,.047,.069,.104]):
        e = time(.134)
        pitch = U(300,520)
        wood = sum(amp*np.sin(TAU*e*pitch*k)*pulse(e,.0008,.042/k) for k,amp in [(1,.34),(2.4,.15),(3.3,.082)])
        y = .41*pulse(e,.0012,U(.006,.021))*noise(e,1590,6100)+wood
        tap(x,U(.16,.44)*y,at,(-1)**i*.26)
    save(ambience(x,.35,.9),rms=-22.6,peak=-4.6)
    t = begin('eechip',.311)
    u = t/.198
    f = 1180+230*np.sin(PI*np.minimum(1.,u)**.72)
    f -= 473*np.clip((u-.56)/.42,0,1)**1.39
    f += 22*np.sin(TAU*t*31)+31*noise(t,32,93)
    phase = (TAU/F)*np.cumsum(f)
    line = np.sin(phase)+(.26+.17*u)*np.sin(2*phase+.51)+.14*np.sin(3*phase+1.6)+.06*np.sin(4*phase)
    line *= .831+.169*np.sin(TAU*t*67+.44*np.cos(t*382))
    line += .102*noise(t,1040,3810)+.076*noise(t,1920,6090)*np.clip(u-.25,0,.8)
    line *= np.sin(PI*np.clip(u,0,1))**1.28
    x = .019*mist(t,1070,4770)*np.sin(PI*t/t[-1])**2
    tap(x,line,0)
    save(ambience(x,sec=.225,dry=.92,depth=.68),rms=-21.2)
    t = begin('barbs',.258)
    x = (.31*mist(t,436,2071,.32)+.25*mist(t,2160,6810,.62))*pulse(t,.023,.058)
    for i in range(32):
        e = time(U(.007,.032))
        y = noise(e,1030,6290)*np.maximum(0.,np.sin(PI*e/e[-1]))**2
        tap(x,U(.017,.087)*y,U(.007,.145),U(-.53,.53))
    save(x,rms=-22.3)
    t = begin('wet_shake',1.344)
    x = .133*mist(t,390,4190,.73)*pulse(t,.202,.443)
    for i,at in enumerate([.034,.159,.299,.435,.566,.699,.813,.942]):
        e = time(.191)
        p = .92*np.sin((i+1)*PI/9)**.66
        rustle = (.64*noise(e,233,1281)+.57*noise(e,1630,6700))*pulse(e,.023,.043)
        tap(x,p*rustle,at,(-1)**i*.42)
    spray = np.zeros_like(x)
    grains(spray,137,1230,5610,.004,.00021,.142,.74)
    grains(spray,86,581,1780,.011,.00031,.057,.49)
    x += .16*sig(spray)*pulse(t,.117,.601)
    save(x,rms=-21.6,limit=True)


def grip_and_mist():
    # The perch is always a physical branch. On release the two feet ease
    # their grip in sequence and leave the bark flexing, not a second landing.
    t = begin('grip', .378)
    x = .083*mist(t,550,1970,.81)*pulse(t,.016,.037)
    for k,start in enumerate([.008,.014,.032,.051,.056,.084]):
        e = time(U(.048,.15))
        f0 = U(441,837)
        grain = noise(e,913,4360)*pulse(e,.00074,U(.0037,.0086))
        twig = tone(f0*(1.-.137*np.minimum(1.,e/.047)))*pulse(e,.003,.026)
        scrape = noise(e,270,1150)*pulse(e,.0042,.012)
        tap(x,.48*grain+.16*twig+.36*scrape,start,(-1.)**k*U(.25,.57))
    # A subdued rebound and a softer rustle of moving feathers.
    x += .074*mist(t,240,508,.32)*bell(t,.073,.028,.05)
    x += .032*mist(t,1340,6130,.76)*bell(t,.089,.056,.063)
    save(ambience(x,.31,.92,depth=.68),rms=-22.2,peak=-4.5,limit=True)

    # Above a waterfall the falcon brushes hanging spray, not deep water.
    # Fine, directional grains and two passes of spray across the wings.
    t = begin('mist', .897)
    x = .18*mist(t,431,1820,.34)*pulse(t,.022,.132)
    x += .27*mist(t,1280,5750,.8)*pulse(t,.018,.138)
    x += .18*mist(t,3120,9340,.85)*pulse(t,.038,.16)
    dust = np.zeros_like(x)
    for i,at in enumerate([.014,.06,.153,.211,.285,.387]):
        e = time(U(.031,.158))
        pan = (-1.)**i*U(.33,.86)
        tap(x,.24*noise(e,1630,7340)*pulse(e,.0048,.032),at,pan)
        grains(dust,int(U(61,205)),1050,8260,.0036,.00018,.116,.71,local=(at,at+e[-1],pan,.13))
    x += .139*sig(dust)*pulse(t,.019,.286)
    save(ambience(x,.66,.85,depth=1.28),rms=-21.8,peak=-4.65,limit=True)


def landmarks():
    # A pulse of compressed air at the open meridian. A short filtered
    # pressure front and two round-trip echoes off the opposite masonry;
    # neither a pitched notification nor background music.
    t = begin('arch', 1.231)
    head = mist(t,79,302,.26)*pulse(t,.018,.104)*.53
    head += mist(t,268,887,.44)*pulse(t,.029,.122)*.36
    head += mist(t,880,5110,.78)*pulse(t,.022,.091)*.12
    x = head.copy()
    for height,strength,duration,side in [(371,.26,.23,-.52),(286,.22,.33,.31),
                                            (635,.15,.22,.62),(929,.13,.166,-.31)]:
        rich = noise(t,height*.97,height*1.08,4)*(.57+.43*wind(t,.39))
        down = noise(t,height*.79,height*.93,4)
        arriving = np.minimum(1.,t/.159)
        whistle = rich*(1.-arriving)+down*arriving
        x += gain_pan(side)*strength*whistle*pulse(t,.029,duration)
    wall = head.mean(axis=0)
    for i,delay in enumerate([.091,.102,.136,.174,.198,.284,.361]):
        echo = filter_(wall,137.,3360./(1.+i*.24),2)
        tap(x,echo*(.201/(1.+i*.28)),delay,(-1.)**i*.72)
    x *= np.minimum(1.,np.maximum(0.,(t[-1]-t)/.43))
    save(ambience(x,.89,.92,.026,1.22),rms=-22.1,peak=-5.4,limit=True)

    # Seven unequal brass pendants under the wind tree. A few edges meet
    # on a gust. Inharmonic bending modes die away at different rates.
    scales = (702,763,810,852,785,713,749)
    steps = [
        [(0.,1,.87),(.031,2,.61),(.209,1,.46),(.311,3,.54)],
        [(0.,5,.84),(.097,4,.63),(.153,6,.41),(.42,0,.32)]
    ]
    for take,taps in enumerate(steps):
        t = begin('brass_'+str(take),2.173+.047*take)
        x = np.zeros((2,len(t)))
        for start,k,strength in taps:
            e = time(1.71)
            f = scales[k]*U(.996,1.004)
            strike = .14*noise(e,1120,4810)*pulse(e,.0008,.0091)
            for ratio,level,decay in [(1.,.34,.458),(1.017,.12,.366),(2.72,.157,.27),
                                      (4.39,.084,.144),(6.92,.055,.107)]:
                swell = .93+.07*np.sin(TAU*2.7*e+U(0.,TAU))
                wave = np.sin(TAU*e*(f*ratio)+U(-.5,.5))
                strike += level*wave*pulse(e,.0021,decay)*swell
            strike *= np.minimum(1.,np.maximum(0.,(e[-1]-e)/.42))
            tap(x,strike*strength,start,.105*(k-3))
        x += .015*mist(t,650,2710,.77)*pulse(t,.042,.301)
        save(ambience(x,.66,.72,.025,1.22),rms=-24.5,peak=-6.5)


def rain():
    t = begin('rain',16.84)
    body = .27*mist(t,256,1100,.55)+.35*mist(t,980,3400,.79)+.23*mist(t,3200,9460,.89)
    x = np.zeros_like(body)
    grains(x,5823,1660,5927,.0034,.00032,.038,1.03)
    x = (body+.151*sig(x))*(.71+.28*wind(t,4.7))
    save(x,loop=True,rms=-21.2,limit=True)
    t = begin('thunder',7.23)
    body = mist(t,36,101,.15,3)
    echo = mist(t,111,308,.42,3)+.19*mist(t,370,960,.59)
    x = np.zeros_like(body)
    # A muted rolling arrival: low-frequency body follows high distant branches.
    for i,(at,gain,length) in enumerate([(0,.93,1.32),(.234,.62,1.1),(.67,.75,.73),(1.21,.65,.76),
                                          (1.86,.48,.9),(2.64,.35,.7),(3.31,.32,.82),(4.17,.23,.62),(4.77,.16,.53)]):
        e = np.maximum(0,t-at)
        x += gain*(pulse(e,.132,length)*body+(.49 if i==0 else .32)*pulse(e,.075,length*.68)*echo)
    x *= (.59+.41*wind(t,.94))*np.clip((t[-1]-t)/1.31,0.,1.)
    save(ambience(x,sec=1.11,dry=.79,depth=1.5),rms=-22.6,peak=-4.6,quality=4.2)


if __name__ == '__main__':
    liquid()
    draught()
    woodlands()
    small_calls()
    falcon()
    grip_and_mist()
    landmarks()
    rain()

