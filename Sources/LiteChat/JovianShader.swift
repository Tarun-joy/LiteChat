// A continuous, illustrative trip from the Galilean moons out to the Milky Way.
// A shared camera projects the sky, historical positions and current bodies at any scrub time.
enum JovianShader {
    private static let segments = 512
    static let trails = 13 * segments // eight planets, four moons and the Sun's galactic path
    static let bodies = 4 + 9 + 4 // moons behind Jupiter, Sun and planets, foreground moons
    static let source = #"""

// Rotating belts in cylindrical coordinates. Fold the winds around an elliptical storm.
float3 jovianBands(float3 n, float t) {
    float2 p=spin(n.xy,-.19);
    float longitude=atan2(p.x,n.z)+.185*t-.8;
    float latitude=asin(clamp(p.y,-1.,1.));
    float2 storm=float2(atan2(sin(longitude),cos(longitude)),latitude-.345)/float2(.245,.109);
    float radius=length(storm);
    float2 churn=spin(storm,2.9*glow(radius,.87));
    float2 wind=direction(longitude+.042*sin(latitude*22.)*sin(.26*t));
    float2 q=wind*5.+float2(0.,latitude*24.);
    q+=churn*glow(radius,1.1)*2.7;
    float waves=clouds(q);
    float wisps=clouds(q*4.2+waves*3.);
    float y=latitude+.042*(waves-.5)+.012*(wisps-.5)+churn.y*.16*glow(radius,1.);
    float belts=.77*glow(abs(y)-.24,.071)+.49*glow(abs(y)-.52,.038)+.28*glow(y+.72,.11);
    float fine=.065*sin(104.*y+3.*waves)+.038*sin(256.*y+4.*wisps);
    float3 cream=float3(1.,.886,.717);
    float3 ochre=float3(.61,.254,.12);
    float amount=saturate(belts+fine+.38*(waves-.43)+.24*(wisps-.5));
    float3 col=mix(cream,ochre,amount);
    col=mix(col,float3(.46,.357,.3),.58*smoothstep(.56,1.4,abs(y)));
    if (radius<1.55) {
        float swirl=clouds(spin(churn,2.3*radius-.55*t)*4.);
        float edge=radius+.105*(swirl-.5);
        col=mix(col,cream,.82*glow(edge-1.04,.17));
        float3 red=mix(float3(.68,.16,.058),float3(1.,.582,.31),.68*swirl+.3*glow(edge-.76,.17));
        col=mix(col,red,1.-smoothstep(.81,1.,edge));
    }
    return col*(.97+.09*noise(q*23.))+.16*pow(1.-n.z,3.);
}

struct Journey {
    float2 centre;
    float span, time, closeup, drift, stream, shell, galaxy, scale, angle;
    float2 sun, jupiter;
};

// The inner moons have a 4:2:1 rhythm. Distances and periods are exaggerated for visibility.
constant float4 satellites[] = {
    float4(.031,1.72,.33,.00152), float4(.040,.86,2.67,.00136),
    float4(.050,.43,5.3,.00205), float4(.060,.19,1.14,.00178)
};

float2 jovianOrbit(uint i,float age,Journey c) {
    float4 w=worlds[i];
    float2 p=direction(w.z-w.y*(c.time-age))*w.x;
    p.y*=mix(.63+.16*sin(.24*c.time),.305,c.stream);
    p.y+=age*.064*c.stream;
    return spin(p,-.42+.24*cos(.21*c.time)+.58*c.stream);
}

float2 galacticPath(float t) {
    return spin(.33*direction(.086*t-2.84)*float2(1.,.71),-.32);
}

Journey journeyCamera(constant Frame &f) {
    Journey c;
    float t=f.view.z;
    // Ease the camera back in without reversing orbital motion.
    float stage=30.-abs(fmod(t,60.)-30.);
    c.time=t;
    c.closeup=1.-smoothstep(5.6,11.5,stage);
    c.drift=smoothstep(2.3,5.7,stage);
    c.stream=smoothstep(14.,18.5,stage);
    c.shell=smoothstep(18.5,22.7,stage);
    c.galaxy=smoothstep(22.,29.,stage);
    c.scale=exp2(3.04*c.closeup-.62*c.stream-1.34*c.shell-5.4*c.galaxy);
    float y=f.film.z<150. ? .5 : mix(.32,.5,f.controls.w);
    c.span=min(.97*f.view.x,f.view.y*min(1.07,2.65*y))*f.camera.z;
    c.centre=(float2(.5,y)+f.camera.xy)*f.view.xy;
    c.angle=f.camera.w;
    float2 j=jovianOrbit(5,0.,c)*c.scale;
    float2 follow=float2(.04*sin(.65*t),-.08*smoothstep(2.,5.,stage));
    float2 head=float2(.035,-.20)*c.stream;
    head=mix(head,float2(0.,-.055),c.shell);
    head=mix(head,galacticPath(t),c.galaxy);
    c.sun=mix(head,follow-j,smoothstep(.0,.94,c.closeup));
    c.jupiter=c.sun+j;
    return c;
}

float2 jovianMoon(uint index,float age,Journey c) {
    float4 m=satellites[index];
    float2 p=direction(m.z-m.y*(c.time-age))*m.x;
    p.y*=.46+.18*sin(.64*c.time-.7);
    p.y+=age*.0048*c.drift;
    return spin(p,.19+.25*sin(.73*c.time));
}

float2 journeyPoint(uint id,float age,Journey c) {
    if (id==0) return galacticPath(c.time-age);
    if (id<=8) return c.sun+c.scale*jovianOrbit(id,age,c);
    return c.jupiter+c.scale*jovianMoon(id-9,age,c);
}

fragment float4 jovianSky(float4 pos [[position]],constant Frame &f [[buffer(0)]]) {
    Journey c=journeyCamera(f);
    float2 p=spin(pos.xy-c.centre,-c.angle)/c.span;
    float2 q=spin(p,.89+.076*sin(c.time*.18))+float2(.014*c.time,.09);
    float dust=clouds(q*5.);
    float bank=glow(q.y+.27*(dust-.5),.154);
    float grit=noise(q*345.);
    float3 mist=mix(float3(.22,.36,.65),float3(.81,.49,.32),noise(q*2.3));
    float3 light=mist*(.042+bank*(.12+.65*grit))*dust*dust;
    light+=float3(.69,.83,1.)*(.68*stars(q,42.,c.time,.067)+(.26+bank)*stars(q,145.,c.time,.05));
    float shell=c.shell*(1.-smoothstep(0.,.46,c.galaxy));
    if (shell>0.) {
        float2 d=(p-c.sun-float2(0.,.055))/(.43+1.-c.shell);
        float r=length(d);
        float gas=clouds(d*6.+.064*c.time);
        float rim=glow(r-1.+.038*(gas-.5),.013)+.42*glow(r-1.,.07);
        light+=float3(.19,.55,1.)*shell*(rim*(.16+.81*gas*gas)+.108*gas*(1.-smoothstep(.89,1.,r)));
    }
    if (c.galaxy>0.) {
        float2 disc=spin(p,.32)/(.56+2.*(1.-c.galaxy));
        float3 galaxy=spiralGalaxy(disc,.71,c.time*.37);
        light=mix(light,galaxy*(.76+.58*grit),c.galaxy);
    }
    // This pass already draws the star field. Skip the second sky in the shared colour pass.
    return solarScene(pos.xy/f.view.xy,saturate(light),1.,0.,f,false);
}

struct JourneyLine {
    float4 position [[position]];
    float3 ink;
    float side, strength;
};

vertex JourneyLine jovianTrail(uint corner [[vertex_id]],uint strand [[instance_id]],
                               constant Frame &f [[buffer(0)]]) {
    const uint segments=\#(segments);
    Journey c=journeyCamera(f);
    uint id=strand/segments;
    float age=float(strand%segments)/float(segments);
    float duration, strength;
    float3 ink;
    if (id==0) {
        duration=tau/.086;
        strength=.82*smoothstep(.74,1.,c.galaxy);
        ink=float3(1.,.68,.30);
    } else if (id<=8) {
        duration=mix(tau/worlds[id].y,14.,c.stream);
        strength=(1.-smoothstep(.24,.93,c.closeup))*(1.-smoothstep(.0,.57,c.galaxy));
        strength*=mix(.49,.95*(1.-smoothstep(.13,1.,age)),c.stream);
        ink=mix(pigment[id],float3(1.),.24);
    } else {
        // Grow the trace from the starting position, not from a pre-drawn ellipse.
        duration=min(c.time,min(10.,tau/satellites[id-9].y));
        strength=.94*smoothstep(.28,.99,c.closeup)*(1.-smoothstep(.45,1.,age));
        ink=id==9 ? float3(.34,.86,1.) : (id==10 ? float3(1.,.64,.22) :
            (id==11 ? float3(.80,.56,1.) : float3(.29,1.,.88)));
    }
    if (strength<=.001) return {float4(2.),float3(0.),0.,0.};
    float2 a=journeyPoint(id,age*duration,c);
    float2 b=journeyPoint(id,(age+1./float(segments))*duration,c);
    float2 delta=b-a;
    float2 normal=float2(-delta.y,delta.x)/max(1e-7,length(delta));
    float side=corner%2==0 ? -4. : 4.;
    float2 local=c.span*(corner<2 ? a : b)+side*normal;
    float2 pixel=c.centre+spin(local,c.angle);
    return {flightClip(pixel,f),ink,side,strength};
}

fragment float4 jovianThread(JourneyLine in [[stage_in]],constant Frame &f [[buffer(0)]]) {
    float3 tint=mix(f.inkA.rgb,f.inkB.rgb,in.ink.r);
    float3 colour=mix(in.ink,tint,f.film.x)*(f.film.y>.5 ? 1. : .5);
    float line=glow(in.side,.68)+.14*glow(in.side,2.1);
    float coverage=solarCoverage(in.position.xy/f.view.xy,f);
    return float4(colour,saturate(line*coverage*in.strength*(.4+f.controls.y)));
}

vertex BodyVertex jovianBody(uint corner [[vertex_id]],uint instance [[instance_id]],
                             constant Frame &f [[buffer(0)]]) {
    Journey c=journeyCamera(f);
    bool moon=instance<4 || instance>=13;
    uint id=moon ? 9+(instance>=13 ? instance-13 : instance) : instance-4;
    float2 point=id==0 ? c.sun : journeyPoint(id,0.,c);
    uint material=moon ? 9 : id;
    float visibility=1.-smoothstep(.02,.48,c.galaxy);
    float radius;
    if (moon) {
        float4 m=satellites[id-9];
        bool front=sin(m.z-m.y*c.time)>0.;
        visibility=(front==(instance>=13)) ? smoothstep(.2,.8,c.closeup) : 0.;
        radius=m.w*c.scale;
    } else {
        radius=worlds[id].w*c.scale;
        if (id==0) {
            visibility=1.-smoothstep(.37,.78,c.closeup);
            radius=mix(radius,.009,c.galaxy);
        } else if (id!=5) {
            visibility*=1.-smoothstep(.3,.83,c.closeup);
        }
    }
    float2 light=c.sun-point;
    light=light/max(.001,length(light));
    light=mix(light,float2(-.58,-.42),c.closeup);
    float extent=id==0 ? 5. : (id==6 ? 2.6 : 1.75);
    float2 local=float2(corner<2 ? -1. : 1.,corner%2==0 ? -1. : 1.)*extent;
    radius=max(.65,c.span*radius);
    float2 xy=c.centre+spin(c.span*point+local*radius,c.angle);
    if (visibility<=.001) xy=float2(-1.);
    return {flightClip(xy,f),local,light,radius,visibility,material};
}
"""#
}
