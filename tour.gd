extends RefCounted
## A ground-referenced flight director, not a cutscene. The pilot requests
## heading, airspeed and sink from the same constrained model used by hand.
## The controller still samples thermals, collision, slope and moving water.
##
## Control marks: world x, absolute y, world z, desired speed through air.
## The two low passes, the stone ring and the maple turn are hand framed.
const TRACK := [
    # Солнечное русло
    Vector4(0,115,290,18), Vector4(3,110,256,22), Vector4(14,99,225,25),
    Vector4(41,75,180,28), Vector4(69,42,138,29), Vector4(87,20,104,24),
    Vector4(76,14.4,79,20), Vector4(55,13.35,47,19), Vector4(45,13.35,27,19),
    Vector4(38,14.4,1,16),
    # Дыхание каскада
    Vector4(41,17,-20,17), Vector4(58,23,-34,18), Vector4(86,38,-36,17),
    Vector4(119,56,-42,15), Vector4(141,75,-61,14), Vector4(152,90,-84,14),
    Vector4(155,97,-105,19), Vector4(151,96,-140,24),
    # Роща Корневода
    Vector4(157,103,-193,27), Vector4(184,129,-255,24), Vector4(201,142,-304,21),
    Vector4(210,146,-353,24), Vector4(138,146,-382,28), Vector4(32,105,-348,31),
    Vector4(-38,53,-309,28), Vector4(-95,25,-292,22),
    # Затонувшие врата
    Vector4(-124,17,-309,19), Vector4(-144,13.65,-335,19), Vector4(-163,13.29,-363,18),
    Vector4(-182,13.5,-389,19), Vector4(-204,16,-413,19), Vector4(-239,51,-477,20),
    Vector4(-272,99,-533,17), Vector4(-322,159,-549,15), Vector4(-351,198,-512,16),
    Vector4(-330,201,-459,18),
    # Кольцо Зенита
    Vector4(-310,199,-410,22), Vector4(-292,193,-367,24), Vector4(-237,169,-271,29),
    Vector4(-225,129,-174,35), Vector4(-267,115,-68,34), Vector4(-297,96,23,31),
    Vector4(-251,74,114,26), Vector4(-165,82,152,30), Vector4(-73,88,104,33),
    Vector4(19,93,61,35),
    # К ветрам востока
    Vector4(167,89,80,40), Vector4(296,118,136,41), Vector4(420,163,165,41),
    Vector4(550,166,135,43), Vector4(652,162,94,43), Vector4(768,171,18,37),
    Vector4(850,154,-86,36), Vector4(929,98,-170,31), Vector4(1044,91,-205,24),
    # Багряное сердце
    Vector4(1104,85,-156,20), Vector4(1161,101,-149,24), Vector4(1213,120,-239,32),
    Vector4(1308,143,-311,28), Vector4(1377,202,-333,23), Vector4(1425,246,-377,22),
    Vector4(1482,249,-415,21), Vector4(1546,255,-394,25), Vector4(1584,216,-295,32),
    Vector4(1512,138,-200,36), Vector4(1451,82,-124,36), Vector4(1402,26,-32,29),
    # Шепчущий брод
    Vector4(1401,15,37,21), Vector4(1421,16,107,21), Vector4(1412,28,186,22),
    Vector4(1383,42,248,22), Vector4(1305,73,271,31), Vector4(1176,74,224,36),
    Vector4(1053,97,273,40), Vector4(930,122,321,42), Vector4(803,149,298,42),
    # Встречный свет
    Vector4(636,176,313,43), Vector4(443,182,373,43), Vector4(308,134,419,41),
    Vector4(177,115,458,41), Vector4(51,110,439,33), Vector4(1,114,361,23),
]
const CHAPTERS := [
    [0, "Солнечное русло"],
    [10, "Дыхание каскада"],
    [18, "Роща Корневода"],
    [26, "Затонувшие врата"],
    [36, "Кольцо Зенита"],
    [46, "К ветрам востока"],
    [55, "Багряное сердце"],
    [67, "Шепчущий брод"],
    [76, "Встречный свет"],
]
const SPACING := 2.4
# Arc distance in metres, side angle, lens pitch offset and boom in metres.
# Hold the river in full view before swinging out past the crest. High turns
# use an off-axis shoulder, never a hard edit, teleport or detached camera.
const LENS := [
    Vector4(0.,-.19,-.02,3.30),Vector4(78.,.14,.02,2.50),
    Vector4(169.,.26,.04,2.20),Vector4(255.,.05,-.094,2.84),
    Vector4(320.,-.04,-.05,2.72),Vector4(411.,-.14,.13,2.19),
    Vector4(490.,.11,.07,2.34),Vector4(560.,1.76,.07,2.14),
    Vector4(620.,2.34,.154,1.96),Vector4(729.,.08,-.095,2.54),
    Vector4(875.,-.29,-.014,2.40),Vector4(1025.,-.14,.08,3.44),
    Vector4(1130.,.04,-.067,2.38),Vector4(1205.,.04,-.216,2.96),
    Vector4(1288.,.14,.04,2.26),Vector4(1430.,-1.10,.072,2.12),
    Vector4(1510.,-.08,.093,2.50),Vector4(1602.,0.,.113,2.71),
    Vector4(1698.,.06,-.108,2.26),Vector4(1850.,-.76,-.028,2.65),
    Vector4(1981.,.04,.10,2.66),Vector4(2162.,-.19,-.19,2.27),
    Vector4(2327.,-.81,.085,2.65),Vector4(2540.,-2.13,.185,2.11),
    Vector4(2670.,-1.35,.17,2.32),Vector4(2891.,-.08,.07,3.34),
    Vector4(3250.,.225,.017,2.95),Vector4(3430.,.03,.026,2.81),
    Vector4(3635.,-.60,-.083,2.53),Vector4(3714.,-.19,-.25,2.22),
    Vector4(3820.,.34,-.065,2.51),Vector4(4016.,.15,.095,2.81),
    Vector4(4218.,-.15,-.095,2.19),Vector4(4329.,-.63,.119,3.64),
    Vector4(4472.,-.25,-.01,2.46),Vector4(4600.,-.05,.054,2.55),
    Vector4(4754.,.23,-.08,2.80),Vector4(4836.,1.44,.115,2.07),
    Vector4(4943.,.08,-.068,2.20),Vector4(5080.,.17,.145,2.87),
    Vector4(5310.,-.85,.102,2.30),Vector4(5606.,-.08,.03,3.19),
    Vector4(5780.,.27,.125,3.89),Vector4(6012.,1.82,.18,2.46),
    Vector4(6220.,2.48,.13,1.93),Vector4(6446.,.42,-.13,2.92),
    Vector4(6536.5,-.19,-.02,3.30)
]
var active := false
var joined := false
var chapter := ""
var distance := 0.0
var length := 0.0
var heading := 0.0
var speed := 0.0
var climb := 0.0
var rate := 0.0
var ribbon := PackedVector2Array()
var _path := PackedVector3Array()
var _pace := PackedFloat32Array()
var _starts := PackedFloat32Array()
var _index := 0
var _point := Vector3.ZERO
var _meter := 1.0

func _init() -> void:
    var steps := PackedFloat32Array([0.0])
    var pts := PackedVector3Array()
    for i in TRACK.size():
        var a:Vector4 = TRACK[i]
        var b:Vector4 = TRACK[(i+1)%TRACK.size()]
        pts.append(Vector3(a.x,a.y,a.z))
        length += Vector2(a.x-b.x,a.z-b.z).length()
        steps.append(length)
    for section:Array in CHAPTERS:
        _starts.append(steps[section[0]])
    var count := ceili(length/SPACING)
    _meter = length/float(count)
    var k := 0
    for i in count:
        var d := i*_meter
        while d>steps[k+1]:
            k+=1
        var n:=(k+1)%pts.size()
        var p:=(k-1+pts.size())%pts.size()
        var m:=(k+2)%pts.size()
        var timespan:=steps[k+1]-steps[k]
        var t:=(d-steps[k])/timespan
        var ta:=steps[p]-steps[k] if k>0 else steps[p]-length
        var tb:=steps[n+1]-steps[n]+timespan
        var point:=pts[k].cubic_interpolate_in_time(pts[n],pts[p],pts[m],t,timespan,ta,tb)
        var v:=lerpf(TRACK[k].w,TRACK[n].w,smoothstep(0.,1.,t))
        _path.append(point)
        _pace.append(v)
        if i%5==0:
            ribbon.append(Vector2(point.x,point.z))
    ribbon.append(ribbon[0])

func _update_label() -> void:
    chapter = "К маршруту"
    if joined:
        for i in range(_starts.size()-1,-1,-1):
            if distance>=_starts[i]:
                chapter=CHAPTERS[i][1]
                break

func _at(s:float) -> Vector3:
    var w:=fposmod(s,length)/_meter
    var i:=mini(int(w),_path.size()-1)
    return _path[i].lerp(_path[(i+1)%_path.size()],w-i)

func _on_plane(v:Vector3) -> Vector2:
    return Vector2(v.x,v.z)

func _project(p:Vector2) -> void:
    var best:=INF
    var found:=_index
    var param:=0.
    # A local search must not jump to the crossing a kilometre ahead.
    for off in range(-4,7):
        var i:=posmod(_index+off,_path.size())
        var p0:=_on_plane(_path[i])
        var ab:=_on_plane(_path[(i+1)%_path.size()])-p0
        var t:=clampf((p-p0).dot(ab)/maxf(ab.length_squared(),.001),0.,1.)
        var err:=p.distance_squared_to(p0+t*ab)
        if err<best:
            found=i
            param=t
            best=err
    _index=found
    distance=fposmod((found+param)*_meter,length)

func start(at:Vector3, bearing:float) -> void:
    active=true
    var p:=_on_plane(at)
    var best:=INF
    var forward:=Vector2(-sin(bearing),-cos(bearing))
    for k in _path.size():
        var q:=_path[k]
        var gap:=_on_plane(q)-p
        var toward:=forward.dot(gap.normalized())
        var cost:=gap.length_squared()+pow(.29*(at.y-q.y),2)+maxf(0.,-toward)*2100.
        if cost<best:
            best=cost
            _index=k
    _project(p)
    var near:=_at(distance)
    var offset:=p.distance_to(_on_plane(near))
    joined=offset<18.0 and forward.dot((_on_plane(_at(distance+14.))-p).normalized())>.27
    if not joined:
        distance=fposmod(distance+clampf(offset*.32,42.,178.),length)
        _index=mini(int(distance/_meter),_path.size()-1)
    _point=_at(distance)
    heading=bearing
    rate=0.
    _update_label()

func stop() -> void:
    active=false
    joined=false
    chapter=""

func sample(at:Vector3, bearing:float, through:float, air:Vector3, dt:float) -> void:
    var p:=_on_plane(at)
    var w:=_on_plane(air)
    var direction:=Vector2(-sin(bearing),-cos(bearing))
    var ground_speed:=clampf((direction*through+w).length(),9.,57.)
    var gap:=p.distance_to(_on_plane(_point))
    if not joined and gap<maxf(20.,ground_speed*1.1):
        joined=true
    if joined:
        _project(p)
        _point=_at(distance)
        gap=p.distance_to(_on_plane(_point))
        if gap>58.0:
            # Even an extreme entry from behind gets a new intercept,
            # rather than orbiting a missed course mark indefinitely.
            start(at,bearing)
    _update_label()
    var i:=_index
    var n:=(i+1)%_path.size()
    var progress:=clampf(distance/_meter-i,0.,1.)
    var pace:=lerpf(_pace[i],_pace[n],progress)
    var lead:=clampf(ground_speed*.57,10.,27.)
    var mark:=_at(distance+lead) if joined else _point
    var towards:=(_on_plane(mark)-p).normalized()
    var target:=towards*maxf(12.,pace+w.dot(towards))-w
    var error:=angle_difference(bearing,atan2(-target.x,-target.y))
    var curve_limit:=lerpf(1.13,.71,smoothstep(15.,45.,through))
    var desired_rate:=clampf(error*5.45,-curve_limit,curve_limit)
    rate=lerpf(rate,desired_rate,1.-exp(-dt*9.5))
    heading=wrapf(bearing+rate*dt,-PI,PI)
    var turn:=smoothstep(.19,1.16,absf(error))
    speed=lerpf(pace if joined else clampf(14.+gap*.102,14.,34.),10.5,turn)
    var look:=clampf(ground_speed*.62,8.,28.)
    var ahead:=_at(distance+look) if joined else mark
    var span:=look/maxf(11.,ground_speed)
    var rise:=(ahead.y-at.y)/maxf(.48,span)
    if not joined:
        # Keep a generous crest until the physical course has been met.
        rise=(mark.y+smoothstep(15.,135.,gap)*43.-at.y)/maxf(1.,gap*.84/maxf(12.,ground_speed))
    elif gap>8.:
        rise=maxf(rise,lerpf(-12.,10.,smoothstep(8.,36.,gap)))
    climb=clampf(rise-air.y*.74,-34.,23.5)

func composition() -> Vector3:
    if not joined:
        return Vector3(-.12,.025,2.88)
    var t:=distance/length*float(LENS[-1].x)
    var k:=1
    while k<LENS.size()-1 and LENS[k].x<t:
        k+=1
    var mark:Vector4=LENS[k-1].lerp(LENS[k],smoothstep(LENS[k-1].x,LENS[k].x,t))
    return Vector3(mark.y,mark.z,mark.w)

# On a long ridge keep momentum between short powered bouts. There is
# no need to flap through an entire downhill section at the top speed.
func effort() -> int:
    if joined:
        for pulse:Vector2 in [Vector2(1925,1995),Vector2(2263,2338),Vector2(6120,6212)]:
            if distance>=pulse.x and distance<pulse.y:
                return 1
        for drive:Vector2 in [Vector2(2654,2873),Vector2(3046,3258),Vector2(5324,5560),Vector2(5692,5806)]:
            if distance>=drive.x and distance<drive.y:
                return 2
    return 0
