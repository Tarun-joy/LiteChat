// Solar Spiral and Earth Zoom share a projected solar system. Scale and time are illustrative.
// Draw paths as narrow strips and shade each body only inside its own projected bounds.
enum FlightShader {
    static let bodies = 10 // Sun, eight planets, Moon
    private static let segments = 384
    static let trails = (bodies - 1) * segments
    static let source = #"""

// Orbital radius, angular rate, initial phase and visible radius.
constant float4 worlds[] = {
    float4(0.,0.,0.,.041), float4(.071,2.54,.26,.0054),
    float4(.108,1.82,2.1,.009), float4(.158,1.27,-1.9,.011),
    float4(.203,.94,-.3,.007), float4(.272,.56,1.7,.026),
    float4(.339,.39,3.4,.020), float4(.402,.27,.61,.014),
    float4(.469,.19,4.2,.013), float4(.020,2.9,0.,.003)
};
constant float3 pigment[] = {
    float3(1.,.55,.1),float3(.72,.64,.58),float3(1.,.80,.45),
    float3(.1,.54,1.),float3(.98,.32,.14),float3(1.,.68,.47),
    float3(.98,.82,.55),float3(.35,.92,.96),float3(.18,.39,1.),float3(.75,.77,.82)
};

struct Flight {
    float2 centre;
    float span;
    float time;
    float flight;
    float retreat;
    float scale;
    float angle;
};

Flight flightCamera(constant Frame &f) {
    float t=f.view.z;
    float flight=f.controls.x==1. ? 1. : 0.;
    float y=f.film.z<150. ? .5 : mix(flight>.5 ? .30 : .235,.5,f.controls.w);
    float span=min(f.view.x*.94,f.view.y*min(1.,y*2.9))*f.camera.z;
    // The first stage tracks Earth. The second pulls the whole system back into a galaxy.
    float d=.5-.5*cos(t*tau/30.);
    float retreat=smoothstep(.54,.98,d)*(1.-flight);
    float scale=mix(exp2(4.24*(1.-smoothstep(.04,.46,d))-5.1*retreat),.77,flight);
    return {(float2(.5,y)+f.camera.xy)*f.view.xy,span,t,flight,retreat,scale,f.camera.w};
}

float2 worldAt(uint i,float t,Flight c) {
    float4 w=worlds[i];
    float2 q=direction(t*w.y+w.z)*w.x;
    if (c.flight>.5) {
        // Project the orbital plane almost edge-on while the Sun advances along its normal.
        float tilt=.61+.16*sin(.23*c.time);
        return spin(float2(q.x*tilt+.067*(t-c.time),q.y*.75),-.25+.19*sin(.31*c.time));
    }
    return spin(q*float2(1.,.71+.16*cos(.26*c.time)),.39*sin(.22*c.time));
}

float2 flightPoint(uint i,float age,Flight c) {
    float2 earth=worldAt(3,c.time,c);
    float2 offset=worldAt(i,c.time-age,c);
    if (i==9) offset+=earth;
    float2 focus=earth*smoothstep(1.,5.,c.scale);
    float2 sun=mix(float2(0.),float2(.28,-.06),c.retreat)+c.flight*float2(.20+.095*sin(.29*c.time),.035);
    return c.centre+c.span*spin(sun+(offset-focus)*c.scale,c.angle);
}

float4 flightClip(float2 point,constant Frame &f) {
    return float4((point/f.view.xy*2.-1.)*float2(1.,-1.),0.,1.);
}

float3 spiralGalaxy(float2 q,float tilt,float t) {
    q.y/=tilt;
    float r=length(q);
    if (r>1.25) return float3(0.);
    float2 dust=spin(q,.09*t);
    float turbulence=clouds(dust*9.);
    float phase=atan2(q.y,q.x)+4.1*log(.14+r)+.092*t+1.5*(turbulence-.5);
    float arm=glow(sin(2.*phase),.27)+.4*glow(sin(2.*phase+.68),.19);
    float grain=noise(dust*209.);
    float3 core=float3(1.,.73,.38)*(.42*glow(r,.28)+1.35*glow(r,.075));
    float3 gas=mix(float3(1.,.63,.37),float3(.33,.48,1.),smoothstep(.14,.57,r));
    float lanes=(.22+arm)*turbulence*(.25+grain);
    float sparks=stars(dust,112.,t*.4,.05)*(.2+arm);
    return (core+gas*lanes+sparks)*(1.-smoothstep(.20,1.17,r));
}

fragment float4 flightSky(float4 pos [[position]],constant Frame &f [[buffer(0)]]) {
    Flight c=flightCamera(f);
    float2 p=spin(pos.xy-c.centre,-c.angle)/c.span;
    float3 sky=float3(.014,.024,.06)*stars(p+.017*c.time,38.,c.time,.07);
    if (c.flight>.5) {
        float2 q=spin(p-float2(-.06+.21*cos(.16*c.time),-.236),.13*sin(.25*c.time));
        sky+=.67*spiralGalaxy(q*.91,.16+.085*cos(.28*c.time),c.time);
    } else if (c.retreat>0.) {
        float2 q=spin(p,.36+.23*sin(.20*c.time));
        sky+=smoothstep(.0,.75,c.retreat)*spiralGalaxy(q/(.48+1.6*(1.-c.retreat)),.63,c.time);
    }
    return solarScene(pos.xy/f.view.xy,saturate(sky),1.,.5-c.centre.y/f.view.y,f);
}

vertex ThreadVertex flightTrail(uint corner [[vertex_id]],uint strand [[instance_id]],
                                constant Frame &f [[buffer(0)]]) {
    Flight c=flightCamera(f);
    const uint segments=\#(segments);
    uint i=1+strand/segments;
    float age=float(strand%segments)/float(segments);
    float period=i==9 ? tau/worlds[i].y : mix(tau/worlds[i].y,17.,c.flight);
    float2 start=flightPoint(i,age*period,c);
    float2 end=flightPoint(i,(age+1./float(segments))*period,c);
    float2 delta=end-start;
    float2 normal=float2(-delta.y,delta.x)/max(.00001,length(delta));
    float side=(corner%2==0 ? -2. : 2.);
    float2 point=(corner<2 ? start : end)+side*normal;
    float strength=mix(.27,.79*(1.-smoothstep(.04,1.,age)),c.flight)*(1.-c.retreat);
    if (i==9) strength*=smoothstep(2.,8.,c.scale);
    return {flightClip(point,f),float2(fract(.39*float(i)),side),strength,float4(2.)};
}

struct BodyVertex {
    float4 position [[position]];
    float2 local;
    float2 light;
    float radius;
    float visibility;
    uint index [[flat]];
};

vertex BodyVertex flightBody(uint corner [[vertex_id]],uint i [[instance_id]],
                             constant Frame &f [[buffer(0)]]) {
    Flight c=flightCamera(f);
    float2 centre=flightPoint(i,0.,c);
    float2 toSun=flightPoint(0,0.,c)-centre;
    float2 light=spin(toSun/max(.001,length(toSun)),-c.angle);
    float radius=max(.55,worlds[i].w*c.span*c.scale);
    float extent=i==0 ? 5. : (i==6 ? 2.6 : 1.75);
    float2 local=float2(corner<2 ? -1. : 1.,corner%2==0 ? -1. : 1.)*extent;
    float2 point=centre+spin(local*radius,c.angle);
    float visibility=i==0 ? 1. : 1.-smoothstep(.20,.88,c.retreat);
    return {flightClip(point,f),local,light,radius,visibility,i};
}

// Stylised continent silhouettes in longitude/latitude, with finer procedural shorelines.
float landMass(float2 ll,float2 centre,float2 size,float tilt) {
    return 1.-length(spin(ll-centre,tilt)/size);
}
float3 blueMarble(float3 n,float t) {
    float2 xy=spin(n.xy,-.27);
    float2 ll=float2(atan2(xy.x,n.z),-asin(clamp(xy.y,-1.,1.)))*57.29578;
    ll.x=fract((ll.x+163.+t*6.)/360.)*360.-180.;
    float relief=clouds(ll*.071);
    float2 q=ll+8.*(float2(relief,clouds(ll*.13+9.))-.5);
    float land=landMass(q,float2(-106.,49.),float2(43.,20.),.27);
    land=max(land,landMass(q,float2(-99.,26.),float2(19.,9.),.64));
    land=max(land,landMass(q,float2(-60.,-9.),float2(21.,20.),-.3));
    land=max(land,landMass(q,float2(-67.,-29.),float2(9.,27.),.19));
    land=max(land,landMass(q,float2(-42.,72.),float2(17.,12.),-.35));
    land=max(land,landMass(q,float2(9.,15.),float2(27.,19.),.12));
    land=max(land,landMass(q,float2(25.,-6.),float2(15.,30.),-.23));
    land=max(land,landMass(q,float2(22.,51.),float2(26.,13.),-.36));
    land=max(land,landMass(q,float2(90.,52.),float2(72.,21.),-.09));
    land=max(land,landMass(q,float2(88.,33.),float2(37.,15.),.16));
    land=max(land,landMass(q,float2(76.,20.),float2(8.,12.),-.22));
    land=max(land,landMass(q,float2(133.,-25.),float2(19.,12.),-.27));
    land+=.22*(noise(ll*.59)-.5)+.45*(relief-.5);
    float dry=glow(abs(ll.y)-24.,10.);
    float3 ground=mix(float3(.09,.32,.19),float3(.88,.67,.38),saturate(dry+.5-relief));
    float3 sea=mix(float3(.01,.093,.39),float3(.01,.61,.86),.22*relief+.6*glow(land,.06));
    float3 rock=mix(sea,ground,smoothstep(-.033,.033,land));
    rock=mix(rock,float3(.89,.94,1.),smoothstep(68.,76.,abs(q.y)));
    // Keep the weather continuous where longitude wraps around the Pacific.
    float2 wind=float2(xy.x,n.z)*3.5+float2(.22*t,ll.y*.077);
    wind+=direction((ll.x-.05*t)*tau/360.);
    float storm=clouds(wind+2.*clouds(wind*.73))+.19*noise(wind*13.);
    return mix(rock,float3(.95,.98,1.),smoothstep(.55,.84,storm));
}

float3 jovianBands(float3 n, float t);

fragment float4 flightSurface(BodyVertex in [[stage_in]],constant Frame &f [[buffer(0)]]) {
    uint i=in.index;
    float2 p=in.local;
    float r=length(p);
    float t=f.view.z;
    float aa=min(.53,.9/in.radius);
    float alpha=1.-smoothstep(1.-aa,1.+aa,r);
    float3 rgb=pigment[i];
    if (i==0) {
        alpha=1.-smoothstep(1.3,5.,r);
        rgb=photosphere(p,t)+float3(.72,.25,.056)*glow(r,1.36);
    } else {
        float2 ring=spin(p,.34)*float2(1.,3.8);
        float band=length(ring);
        float rings=i==6 ? smoothstep(1.17,1.28,band)*(1.-smoothstep(2.10,2.23,band)) : 0.;
        if (r>1.7 && rings==0.) discard_fragment();
        float3 n=float3(p,sqrt(saturate(1.-r*r)));
        float lit=saturate(dot(n,normalize(float3(in.light,.64))));
        if (r<=1.+aa) {
            if (i==3) {
                rgb=blueMarble(n,t);
            } else if (i==5 && f.controls.x==3.) {
                rgb=jovianBands(n,t);
            } else if (i==5 || i==6) {
                float latitude=spin(p,i==6 ? .34 : -.11).y;
                float bands=sin(latitude*29.+.8*noise(6.*p+.24*t));
                rgb=mix(rgb*.64,float3(1.,.91,.78),.49+.28*bands+.14*cos(latitude*53.));
            } else {
                rgb*=.69+.58*clouds(p*5.+.086*t);
            }
            rgb*=.15+.94*lit;
        }
        float3 rim=i==3 ? float3(.09,.56,1.) : pigment[i]*.48;
        rgb=mix(rgb,rim*.48,1.-alpha)+rim*glow(r-1.,.054);
        alpha=max(alpha,.7*glow(r-1.,.15)*(1.-smoothstep(1.35,1.7,r)));
        if (rings>0. && (ring.y>0. || r>1.)) {
            rgb=float3(.93,.75,.51)*(.8+.16*sin(band*41.)-.5*glow(band-1.83,.043));
            alpha=max(alpha,rings*.94);
        }
    }
    float3 scene=solarScene(in.position.xy/f.view.xy,saturate(rgb),1.,0.,f,i==0 && r>1.2).rgb;
    return float4(scene,alpha*in.visibility);
}
"""#
}
