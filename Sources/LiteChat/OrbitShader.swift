// Stylised Sun–Earth–Moon motion. Distances and periods favour legibility, not scale.
enum OrbitShader {
    static let samples = 13 * 24
    static let curveSegments = samples * 4
    static let source = #"""

constant float tau = 6.2831853;
float2 direction(float a) { return float2(cos(a), sin(a)); }

// Work in pixels so line widths and antialiasing follow the display, not the video.
struct Orrery {
    float2 centre;
    float span;
    float tilt;
    float phase;
    float precession;
};
Orrery orrery(constant Frame &f) {
    float h=f.view.y;
    float title=.5-80./clamp(f.film.z,340.,1200.);
    float y=f.film.z<150. ? .5 : mix(clamp(title-.14,.17,.29),.5,f.controls.w);
    float span=min(f.view.x*.97,h*min(1.17,y*4.6));
    float tilt=min(.94,2.04*y*h/span);
    float2 centre=(float2(.5,y)+f.camera.xy)*f.view.xy;
    return {centre,span*f.camera.z*f.orbit.y,tilt,.38-.39*f.view.z,.069*f.view.z};
}
float2 planet(float a,Orrery o) {
    return .306*direction(a+o.precession)*float2(1.,o.tilt);
}
float2 satellite(float a,Orrery o) {
    return planet(a,o)+.144*direction(14.*a+.75+o.precession)*float2(1.,o.tilt);
}

float3 photosphere(float2 p,float t) {
    float r=length(p);
    float3 sun=float3(1.,.41,.055);
    float3 bloom=sun*(.34*glow(r,.86)+.11*glow(r,2.4));
    if (r>2.) return bloom;
    float2 n=p/max(.001,r);
    float flare=clouds(9.*n+float2(.46*t,r*2.));
    float limb=r-1.-.22*(flare-.5);
    bloom+=sun*(.85*glow(limb,.09)+.74*flare*glow(limb,.27))*(1.-smoothstep(1.55,2.,r));
    if (r>1.15) return bloom;
    float z=sqrt(saturate(1.-r*r));
    float2 q=p*(1.25-.38*z)+float2(.095*t,0.);
    float gas=clouds(7.*q+clouds(4.*q-.21*t)*1.8)+.17*noise(49.*q);
    float cells=1.-smoothstep(.015,.11,abs(gas-.58));
    float3 disc=mix(float3(.97,.25,.016),float3(1.,.91,.47),saturate(.76*gas+.50*cells+.20*z));
    return mix(bloom,disc,1.-smoothstep(-.06,.025,limb));
}

float3 globe(float3 base,float2 p,float2 sun,float t,bool moon,float aa) {
    float r=length(p);
    float3 rim=moon ? float3(.87,.91,1.) : float3(.09,.58,1.);
    if (r>3.) return base;
    base+=rim*(.42*glow(r-1.,.14)+.15*glow(r,.97));
    if (r>1.+aa) return base;
    float3 n=float3(p,sqrt(saturate(1.-dot(p,p))));
    float lit=saturate(dot(n,normalize(float3(sun,.58))));
    float2 q=p*(1.4-.5*n.z)+float2(t*.12,0.);
    float relief=clouds(q*4.8+1.5*clouds(q*2.));
    float3 albedo;
    if (moon) {
        albedo=float3(.64,.68,.75)*(.76+.45*relief);
    } else {
        albedo=mix(float3(.015,.22,.72),float3(.22,.64,.46),smoothstep(.49,.55,relief));
        float vapour=clouds(q*float2(5.,10.)+float2(.26*t,relief));
        albedo=mix(albedo,float3(.94,.98,1.),smoothstep(.52,.73,vapour));
    }
    float3 disc=albedo*(.22+.93*lit)+rim*pow(1.-n.z,3.);
    return mix(base,disc,1.-smoothstep(1.-aa,1.+aa,r));
}

fragment float4 orbitSky(float4 pos [[position]], constant Frame &f [[buffer(0)]]) {
    Orrery o=orrery(f);
    if (f.orbit.x>0.) return solarScene(pos.xy/f.view.xy,float3(0.),1.,.5-o.centre.y/f.view.y,f);
    float2 p=spin(pos.xy-o.centre,-f.camera.w)/o.span;
    float2 earth=planet(o.phase,o);
    float2 moon=satellite(o.phase,o);
    float2 plane=float2(1.,1./o.tilt);
    float t=f.view.z;
    float pixel=1./o.span;
    float ring=abs(length(p*plane)-.306);
    float lunar=abs(length((p-earth)*plane)-.144);
    float3 rgb=photosphere(p/.051,t);
    rgb+=float3(.25,.63,1.)*(.44*glow(ring,1.05*pixel)+.11*glow(ring,.014));
    rgb+=float3(.68,.67,.97)*.29*glow(lunar,.82*pixel);
    rgb=globe(rgb,(p-earth)/.031,normalize(-earth),t,false,pixel/.031);
    rgb=globe(rgb,(p-moon)/.013,normalize(-moon),t,true,pixel/.013);
    return solarScene(pos.xy/f.view.xy,saturate(rgb),1.,.5-o.centre.y/f.view.y,f);
}

// A fixed grid of historical Earth–Moon chords draws a thirteen-petal rosette.
// Each instance covers only a narrow strip. No per-pixel search through the trail.
struct ThreadVertex {
    float4 position [[position]];
    float2 edge;
    float strength;
    float4 bodies;
};
vertex ThreadVertex orbitThread(uint corner [[vertex_id]], uint strand [[instance_id]],
                                constant Frame &f [[buffer(0)]]) {
    Orrery o=orrery(f);
    const uint count=\#(samples);
    bool trail=strand>count;
    float stepAngle=tau/(trail ? float(\#(curveSegments)) : float(count));
    float a=strand==0 ? o.phase : float(trail ? strand-count-1 : strand-1)*stepAngle;
    float age=fract((a-o.phase)/tau);
    float2 start=trail ? satellite(a+stepAngle,o) : planet(a,o);
    float2 delta=satellite(a,o)-start;
    float2 normal=normalize(float2(-delta.y,delta.x));
    float u=corner<2 ? 0. : 1.;
    float side=(corner%2==0 ? -1. : 1.);
    float2 local=o.span*(start+u*delta)+side*normal*2.;
    float2 point=o.centre+spin(local,f.camera.w);
    float2 clip=point/f.view.xy*2.-1.;
    float energy=(1.-smoothstep(.88,1.,age/max(.001,f.orbit.z)))*smoothstep(0.,.01,age);
    float strength=energy*(.77-.36*age)*(trail ? .77 : 1.);
    float2 p=local/o.span;
    float4 bodies=float4((p-planet(o.phase,o))/.031,(p-satellite(o.phase,o))/.013);
    return {float4(clip.x,-clip.y,0.,1.),float2(trail ? .84 : u,side*2.),strand==0 ? .94*min(1.,f.orbit.z*20.) : strength,bodies};
}

fragment float4 orbitThreadColour(ThreadVertex in [[stage_in]],constant Frame &f [[buffer(0)]]) {
    float2 uv=in.position.xy/f.view.xy;
    float3 cold=mix(f.cold.rgb,f.inkA.rgb,f.film.x);
    float3 warm=mix(f.warm.rgb,f.inkB.rgb,f.film.x);
    float3 ink=mix(cold,warm,in.edge.x);
    if (f.film.y<.5) ink*=.47;
    float coverage=1.-smoothstep(.08,1.32,abs(in.edge.y));
    coverage*=smoothstep(.95,1.1,min(length(in.bodies.xy),length(in.bodies.zw)));
    float alpha=coverage*in.strength*solarCoverage(uv,f)*(.32+f.controls.y);
    return float4(ink,saturate(alpha));
}
"""#
}
