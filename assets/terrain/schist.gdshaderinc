// RG is a slope, B a mineral ID, A a baked cavity. Project onto three
// independent planes with matching slopes at the seams. Positions in metres.
uniform sampler2D schist : filter_linear_mipmap_anisotropic, repeat_enable;
vec2 schist_rock(vec3 p,vec3 n,out vec3 bump){
	vec3 a=n*n;
	a=a*a;
	a/=max(.001,a.x+a.y+a.z);
	vec2 zx=vec2(p.z-.12*p.y,p.y+.113*p.z);
	vec2 xx=vec2(p.x+.18*p.y,p.y-.062*p.x);
	vec4 s=texture(schist,zx+vec2(.73,.41));
	vec4 t=texture(schist,p.xz+vec2(.23,.05));
	vec4 u=texture(schist,xx);
	bump=(vec3(0.,s.g-.5,s.r-.5)*a.x+vec3(t.r-.5,0.,t.g-.5)*a.y+vec3(u.r-.5,u.g-.5,0.)*a.z)*2.;
	return s.ba*a.x+t.ba*a.y+u.ba*a.z;
}
vec3 cleavage(vec3 color,vec2 rock,float light){
	float edge=(1.-rock.y);
	vec3 stone=color*(.767+.531*rock.x);
	stone=mix(stone,vec3(.739,.589,.396),.26*light*smoothstep(.57,.84,rock.x));
	return mix(stone,stone*vec3(.38,.47,.59),edge);
}
