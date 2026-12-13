// The lip stays fixed. A parcel accumulates crosswind over its time of
// flight. The curtain, free droplets and plunge pool share the same toe.
vec2 fall_bend(float age,float seconds,float now){
	float gust=.84+.16*sin(.96*now-.63*age*seconds);
	vec2 wind=world_gust.xz;
	vec2 drift=wind/(1.+.161*length(wind));
	float lag=age*seconds;
	return drift*lag*lag*vec2(.042,.027)*gust;
}

vec2 fall_toe(bool east,float now){
	float seconds=sqrt(2.*((east?84.:55.)-10.6)/9.81);
	return fall_bend(.99,seconds,now);
}
