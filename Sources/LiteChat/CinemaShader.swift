// Runtime Metal source keeps SwiftPM builds independent of the optional Xcode Metal toolchain.
// Full-screen effects share a colour pipeline; the orbit also draws instanced thread geometry.
enum CinemaShader {
    static let source = #"""
#include <metal_stdlib>
using namespace metal;

struct Frame {
    float4 view;        // width, height, local clock, effect
    float4 controls;    // variant, intensity, opacity, reading
    float4 paper;       // background and light/dark flag
    float4 inkA;
    float4 inkB;
    float4 film;        // adaptive colour, dark base, height in points, video contrast
    float4 camera;      // normalized pan, zoom, clockwise rotation in radians
    float4 orbit;        // geometry ID, orbital radius, trail length, design speed
    float4 cold;
    float4 warm;
    float dim;          // opt-in, never applied to picker previews
    float nucleus;
    float pathCount;
};

vertex float4 fullscreen(uint i [[vertex_id]]) {
    return float4(i == 1 ? 3.0 : -1.0, i == 2 ? 3.0 : -1.0, 0., 1.);
}

float2 spin(float2 p, float a) {
    float s = sin(a), c = cos(a);
    return float2(c*p.x-s*p.y, s*p.x+c*p.y);
}

float hash21(float2 p) {
    float3 q = fract(p.xyx * float3(.1031,.1030,.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

float noise(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f*f*(3.-2.*f);
    return mix(mix(hash21(i), hash21(i+float2(1,0)), f.x),
               mix(hash21(i+float2(0,1)), hash21(i+1.), f.x), f.y);
}

float clouds(float2 p) {
    return .57*noise(p)+.28*noise(spin(p,.72)*2.13+7.)+.15*noise(p*4.59);
}

float glow(float d, float width) {
    float k = d/width;
    return 1./(1.+k*k);
}

float stars(float2 p, float scale, float t, float size) {
    float2 q = p*scale, cell = floor(q);
    float seed = hash21(cell);
    float2 d = fract(q)-.16-.68*float2(hash21(cell+2.),hash21(cell+4.));
    float radius = length(d);
    float r = radius/(size*(.4+.6*seed));
    float softness = 1.-smoothstep(.105,.16,radius);
    return softness*smoothstep(.63,.99,seed)*(.72+.28*sin(t+seed*145.))*(glow(r,1.)+.12*glow(r,4.));
}

// Layered luminous filaments, a spiral, and a continuous figure-eight with a twisted seam.
float2 flow(float2 p, float t, int v) {
    p = spin(p,.22*sin(.27*t)-.23);
    if (v==1) p = spin(p, 4.6*length(p)-.36*t);
    float2 light = 0.;
    for (int i=0;i<8;i++) {
        float k = float(i)/7., phase = .75*t + k*1.75;
        float d = p.y - .22*sin(5.*p.x+phase) - .092*cos(8.*p.x-.61*t+k) - .12*(k-.5);
        if (v==2) {
            float x = p.x/(.53+.02*cos(phase));
            float y = .49*x*sqrt(max(0.,1.-x*x));
            d = length(float2(max(0.,abs(x)-1.)*.54, abs(p.y-.045*sin(phase+4.*x)) - abs(y)));
        }
        float w = .006+.003*cos(phase+9.*p.x);
        light += float2(k,1.-k)*(.26*glow(d,w)+.065*glow(d,.086))*(.74+.26*sin(phase+8.*p.x));
    }
    return light;
}

float2 aurora(float2 p,float t,int v) {
    if (v==2) p=spin(p,-.38+.09*sin(.41*t));
    float x = p.x + .07*t, y = p.y;
    if (v==1) {
        float2 q = spin(p, .65+.28*sin(.2*t));
        float dust = clouds(q*3.1+float2(.13*t,.08*t));
        float lace = clouds(q*6.+dust*3.-.07*t);
        float band = glow(q.y+.46*(dust-.5),.17);
        return float2(band*lace,band*dust*dust)+stars(p,31.,t,.035);
    }
    float2 a = 0.;
    for (int i=0;i<(v==2?3:2);i++) {
        float j = float(i);
        float q = x+.33*j+.09*sin(5.*x+3.*y+.54*t);
        float edge = .09+.13*j+.11*sin(5.4*q+.3*t)+.05*sin(11.*q-.7*t);
        float h = y-edge+.14;
        float curtain = .45+.55*noise(float2(q*98.,.48*t+j));
        float ray = exp(-max(0.,h)*4.5)*smoothstep(-.09,.015,h);
        a += mix(float2(1,.12),float2(.05,1),saturate(.41*j+1.6*h))*
            (.56*ray*curtain+.18*glow(h,.021));
    }
    return a+stars(p+.004*t,32.,t,.026)*.48;
}

float2 space(float2 p,float t,int v) {
    float r = length(p)+.001;
    float2 q = spin(p,.49);
    float fog = clouds(q*4.+.03*t);
    float2 a = float2(.16,.04)*fog*fog;
    if (v==1) {
        q.y *= 1.64;
        float radial = length(q);
        float2 arms = spin(q, -6.*radial+.14*t);
        float spiral = glow(arms.y,.042+.19*radial)*exp(-2.6*radial);
        a += float2(.24,.73)*spiral*(.5+clouds(arms*16.)) + float2(.85,.31)*glow(radial,.08);
    }
    if (v==2) {
        float angle = atan2(p.y,p.x);
        float lane = floor(angle*32.);
        float d = abs(fract(angle*32.)-.5);
        float z = fract(log(r)*.66-t*(.24+.26*hash21(lane))+hash21(lane+91.));
        a += float2(.5,1.)*glow(d,.079)*glow(z-.65,.086)*smoothstep(.08,.45,r);
        a += .18*glow(r,.15);
    } else {
        a += stars(p+float2(.007*t,.002*t),36.,t,.036)*float2(.92,.85);
        a += stars(p+float2(.014*t,.005*t),16.,.7*t,.032)*float2(.58,.92);
    }
    return a;
}

float2 glass(float2 p,float t,int v) {
    float2 q = spin(p,.48);
    float w = sin(5.*q.x+.68*t+2.1*sin(3.*q.y+t*.37));
    float field = q.y+.16*w+.07*cos(8.*q.y-1.9*q.x-.44*t);
    if (v==2) {
        float f = sin(6.*q.y+w+t*.43)+cos(5.*q.x-t*.53)+.44*sin(9.*q.y+4.*w);
        return float2(glow(f,.19)+.22*glow(f-.6,.32),.57*glow(f+.27,.1)+.1*max(0.,w));
    }
    float pitch = v==1 ? 9. : 4.;
    float u = fract(field*pitch);
    float ridge = glow(u-.14,v==1?.032:.062);
    float edge = glow(u-.82,.07);
    float veil = .28+.72*pow(.5+.5*cos(5.*q.x+t*.52),2.);
    return veil*float2(.47*ridge+.27*u,.43*edge+.16*(1.-u))+.08*clouds(q*6.);
}

float2 eclipse(float2 p,float t,int v) {
    p.y -= v==1 ? -.12 : .08;
    float r = length(p), angle = atan2(p.y,p.x);
    float radius = v==2 ? .285 : .211;
    float d = r-radius;
    float spot = pow(max(0.,cos(angle-.37*t)),8.);
    float flares = noise(float2(angle*13.,.26*t))*.6+.4;
    float outer = smoothstep(-.002,.009,d)*exp(-max(d,0.)*(v==2?18.:7.));
    float2 light = float2(glow(d,.004)*(.66+spot)+outer*flares,outer*.42+spot*glow(d,.048)*smoothstep(-.012,.005,d));
    if (v==1) {
        float h = p.y+.018;
        light *= smoothstep(-.01,.01,h);
        light += float2(.86,.34)*glow(h,.008)*glow(p.x,.44);
        light += float2(.4,.25)*glow(p.x,.26)*glow(h,.16)*noise(float2(5.*p.x,96.*p.y+.7*t));
    }
    return light + stars(p,27.,t,.02)*smoothstep(.03,.17,d);
}

float2 ocean(float2 p,float t,int v) {
    float depth = max(0.,.66-p.y);
    float x = (p.x+.14*depth)/(.92+depth);
    float rays = noise(float2(18.*x+.47*sin(.49*t+8.*x),.22*t));
    rays *= .33+.67*noise(float2(51.*x-t*.22,.29*t));
    float2 a = float2(.65,.26)*(.26+rays)*exp(-depth*1.85);
    if (v==1) {
        float2 q = p*10.;
        float net = sin(q.x+sin(q.y+t*.44))+cos(q.y+sin(q.x-.6*t));
        a += float2(.18,.44)*glow(net,.16)*smoothstep(-.5,.54,p.y);
    }
    float plankton = stars(p-float2(.014*sin(.6*t+4.*p.y),.022*t),v==2?13.:21.,t,v==2?.063:.03);
    return a + float2(.45,1.)*plankton*(v==2?1.4:.52);
}

float2 rain(float2 p,float t,int v) {
    float2 lights = 0.;
    for (int i=0;i<3;i++) {
        float k=float(i);
        float2 q=(p+float2(.05*sin(.17*t+k),.13*k))*float2(4.+3.*k,5.+2.*k);
        float2 c=floor(q);
        float n=hash21(c+k);
        float r=length(fract(q)-.5);
        float bokeh=(.32*glow(r,.18)+.12*glow(r-.22,.037))*smoothstep(.58,.94,n);
        lights+=float2(n,1.-n)*bokeh;
    }
    float2 q = spin(p, v==2 ? -.31 : -.12);
    for(int i=0;i<2;i++) {
        float x=q.x*(i==0 ? 64.:118.);
        float seed=hash21(floor(x)+3.);
        float y=fract(q.y*2.8+t*(.65+seed)+seed*83.);
        float drop=glow(fract(x)-.5,.075)*glow(y-.26,.1)*smoothstep(.2,.83,seed);
        lights+=float2(.36,.49)*drop;
    }
    if (v==1) lights=float2(dot(lights,float2(.58,.65)),0.);
    if (v==2) lights+=float2(.14,.54)*glow(fract((p.x-.19*p.y)*3.+.32)-.5,.041);
    return lights;
}

float2 silk(float2 p,float t,int v) {
    float2 q=spin(p,v==1 ? -.8:.56);
    float warp = sin(4.2*q.x+.42*t)+.44*cos(5.9*q.y-.46*t);
    float u = (v==1?9.:14.)*q.y+3.1*warp+1.3*sin(6.*q.x+warp-.31*t);
    float crest = .5+.5*sin(u);
    float edge = pow(crest,v==2?16.:4.);
    float sheen=.5+.5*cos(3.*q.x-2.9*q.y+.51*t);
    return float2((.28*crest+.54*edge)*sheen,.32*pow(1.-crest,2.)*(1.-sheen)+
                  (v==2?.38:.13)*glow(sin(u+.7),.17));
}

float2 hole(float2 p,float t,int v) {
    p = spin(p, v==1 ? -.37:.17);
    float r = max(.001,length(p)), angle=atan2(p.y,p.x);
    float radius = v==1?.14:.19;
    float2 lens = spin(p*(1.-radius*radius/(r*r)),v==2?.25/r+.1*t:.0);
    float2 a = float2(.54,.7)*stars(lens,29.,t,.031);
    float distance = length(float2(p.x,p.y*4.))-.32;
    float dust = noise(float2(r*92.,angle*3.-t));
    float d = r-radius;
    float fade = smoothstep(-.008,.012,d);
    a += float2(.67,.29)*glow(d,.006)*(.75+.25*cos(5.*angle-t));
    a += float2(.37,.53)*glow(d,.041)*dust;
    if (v!=2) {
        float arc = p.y-.19*glow(p.x,.145);
        float band = (glow(distance,.068)+glow(arc,.02))*glow(p.x,.51);
        a += float2(.86,.31)*band*(.34+.83*dust);
        a += float2(.63,.45)*glow(p.y,.007)*glow(p.x,.37);
    } else {
        a+=float2(.25,.52)*glow(sin(18.*r+.5/r+angle*2.-t),.19)*glow(d,.14);
    }
    return a*fade;
}

float solarCoverage(float2 uv, constant Frame &f) {
    float reading=f.controls.w;
    if (f.dim==0.) return f.controls.z;
    // Lower the light directly under the greeting, composer and transcript.
    float titleY=.5-80./clamp(f.film.z,340.,1200.);
    float title=(1.-smoothstep(.13,.28,abs(uv.x-.5)))*(1.-smoothstep(.024,.092,abs(uv.y-titleY)));
    float composer=(1.-smoothstep(.27,.51,abs(uv.x-.5)))*(1.-smoothstep(.058,.155,abs(uv.y-.51)));
    float margin=smoothstep(.27,.5,abs(uv.x-.5));
    float coverage=mix((1.-.92*title)*(1.-.76*composer),.22+.27*margin,reading);
    return coverage*f.controls.z;
}

float4 solarScene(float2 uv, float3 rgb, float fade, float lift, constant Frame &f, bool skyVisible=true) {
    float t=f.view.z;
    float aspect=f.view.x/f.view.y;
    float2 p=(uv-.5)*float2(aspect,1.);
    float overlay=f.film.x;
    bool dark=f.film.y>.5;
    float peak=max(rgb.r,max(rgb.b,rgb.g));
    float3 ink=mix(f.inkA.rgb,f.inkB.rgb,smoothstep(-.25,.35,rgb.r-rgb.b));
    float3 light=mix(rgb,ink*peak,.74*overlay);
    // Keep black and white fixed so low contrast never reveals the clip boundary.
    light += clamp(f.film.w-1.,-1.,1.)*light*(1.-light)*(2.*light-1.);
    float gain=.42+f.controls.y;
    float3 image=light*fade*gain;

    // Extend the atmosphere to all four edges without stretching planets or repeating them.
    float2 sky=p*min(1.,1.8/aspect);
    float2 q=spin(sky,.36)+float2(.012*t,0.);
    float dust=clouds(q*3.3+.013*t);
    float cloud=glow(q.y+.45*(dust-.5)+.13,.19);
    float mist=(.035+.27*cloud)*dust*dust+.035*glow(length(p+float2(0.,lift)),.46);
    float sparkle=skyVisible ? stars(sky+.001*t,27.,t,.032)+.48*stars(sky-.0006*t,54.,-.7*t,.045) : 0.;
    if (!skyVisible) mist=0.;
    float3 air=mix(f.inkA.rgb,f.inkB.rgb,dust)*mist+sparkle*float3(.65,.8,1.);
    float3 paper=f.paper.rgb;
    float3 space=dark ? mix(float3(.012,.019,.043),paper,mix(.17,.76,overlay)) : paper;
    float3 radiance=saturate(image+air*gain);
    float3 scene=dark ? space+(1.-space)*radiance : space*(1.-saturate(peak*fade*gain+.65*mist+sparkle))+.66*radiance;
    return float4(mix(paper,saturate(scene),solarCoverage(uv,f)),1.);
}

// The source is a light field, not a rectangular overlay. Feather it into a sky
// in window coordinates, so portrait and square originals share the same horizon.
fragment float4 solarFilm(float4 pos [[position]], constant Frame &f [[buffer(0)]],
                          texture2d<float> source [[texture(0)]]) {
    constexpr sampler linearSampler(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 uv=pos.xy/f.view.xy;
    float aspect=f.view.x/f.view.y;
    float2 p=(uv-.5)*float2(aspect,1.);
    int v=int(f.controls.x);
    float reading=f.controls.w;
    float movieAspect=float(source.get_width())/float(source.get_height());
    float height=min(v==0 ? 1.12 : 1.42, aspect*(v==0 ? 1.32 : 1.85));
    float lift=(v==0 ? .23 : (v==1 ? .17 : .245))*(1.-reading);
    if (v==3) {
        // Centre Jupiter's travelling camera. Limit the crop on wide windows
        // and let the surrounding sky fill the rest instead of stretching the film.
        height=clamp(1.12*aspect/movieAspect,1.12,2.4);
        lift=0.;
    }
    float2 local=p+float2(0.,lift)-f.camera.xy*float2(aspect,1.);
    float2 filmUV=spin(local,-f.camera.w)/(f.camera.z*float2(height*movieAspect,height))+.5;
    float2 edge=min(filmUV,1.-filmUV);
    float2 fade=smoothstep(float2(0.),float2(.16,.12),edge);
    float3 rgb=source.sample(linearSampler,filmUV).rgb;
    return solarScene(uv,rgb,fade.x*fade.y,lift,f);
}

fragment float4 cinema(float4 pos [[position]], constant Frame &f [[buffer(0)]]) {
    float2 uv=pos.xy/f.view.xy;
    float2 p=spin((uv-.5-f.camera.xy)*f.view.xy,-f.camera.w)/(min(f.view.x,f.view.y)*f.camera.z);
    p.y=-p.y;
    float t=f.view.z;
    int v=int(f.controls.x);
    float2 light;
    switch (int(f.view.w)) {
        case 1: light=flow(p,t,v); break;
        case 2: light=aurora(p,t,v); break;
        case 3: light=space(p,t,v); break;
        case 4: light=glass(p,t,v); break;
        case 5: light=eclipse(p,t,v); break;
        case 6: light=ocean(p,t,v); break;
        case 7: light=rain(p,t,v); break;
        case 8: light=silk(p,t,v); break;
        case 9: light=hole(p,t,v); break;
        default: return float4(f.paper.rgb,1.);
    }
    float sum=max(.0001,light.x+light.y);
    float3 tint=mix(f.inkA.rgb,f.inkB.rgb,light.y/sum);
    float energy=1.-exp(-sum*(.42+3.2*f.controls.y));
    // Keep the reading column quiet, retaining more colour around its edges.
    float margin=smoothstep(.27,.51,abs(uv.x-.5));
    float ceiling=mix(.86,.34+.18*margin,f.controls.w*f.dim);
    float alpha=ceiling*energy*f.controls.z;
    return float4(mix(f.paper.rgb,tint,alpha),1.);
}
"""# + OrbitShader.source + FlightShader.source + GeometryShader.source + JovianShader.source
}
