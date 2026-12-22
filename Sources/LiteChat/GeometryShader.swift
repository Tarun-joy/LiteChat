import LiteChatCore

extension OrbitDesign.Palette {
    var colours: (UInt32, UInt32) {
        switch self {
        case .dawn: (0x1AE3FF, 0xF597E3)
        case .frost: (0x4074FF, 0x87FAFF)
        case .amber: (0xFF813B, 0xFFF1AF)
        case .iris: (0x9079FF, 0xFF86CF)
        case .mint: (0x20E6BB, 0xFFE18B)
        case .rose: (0xFF537C, 0xFFDB91)
        }
    }
}

/// One body and one trail per track, plus a central body. Draw the current
/// bodies and their histories with the same parametric functions, even when paused.
enum GeometryShader {
    private static let arcs = 896
    private static let chords = 192
    static let segments = arcs + chords
    static let source = #"""

// A full turn in radians traces a complete design. These are artistic paths,
// not predictions of physical positions. The view slowly precesses as a unit.
float2 motif(uint track,float angle,constant Frame &f) {
    float k=float(track);
    float t=f.view.z;
    switch (int(f.orbit.x)) {
        case \#(OrbitDesign.venus.rawValue):
            // Idealised 13 Venus orbits in eight Earth years: five lobes.
            return track==0 ? .30*direction(13.*angle) : .416*direction(8.*angle);
        case \#(OrbitDesign.jupiter.rawValue):
            // Io, Europa and Ganymede trace a 4:2:1 rhythm.
            return (.166+.128*k)*direction(exp2(2.-k)*angle+k*2.094395);
        case \#(OrbitDesign.saturn.rawValue): {
            float2 p=(.30+.066*k)*direction((k+2.)*angle);
            return spin(p*float2(1.,.39+.08*k),k*tau/3.+.19*sin(t*.24+k));
        }
        case \#(OrbitDesign.mars.rawValue): {
            float s=angle+k*tau/14.;
            float bloom=.125+.04*sin(.57*t);
            return (.27*direction(s)+bloom*direction(8.*s))*(1.-.18*k);
        }
        case \#(OrbitDesign.neptune.rawValue): {
            float s=angle+k*tau/18.;
            return spin((.29+.134*cos(9.*s))*direction(s),k*tau/18.+.15*k*sin(.19*t))*(1.-.22*k);
        }
        case \#(OrbitDesign.binary.rawValue):
            return spin(float2(.414*sin(angle),.22*sin(2.*angle)),.64*k)*(1.-.16*k);
        default: {
            // Eight nested tracks with integer rates. Only adjacent tracks are linked.
            float u=k/(f.pathCount-1.);
            return mix(.109,.435,u)*direction((f.pathCount-k)*angle+.44*k);
        }
    }
}

float2 motifPosition(uint track,float age,constant Frame &f,Orrery o) {
    float rate=f.orbit.x==\#(OrbitDesign.venus.rawValue) ? .085 : .34;
    float phase=.17-rate*f.view.z+age*tau;
    float2 p=spin(motif(track,phase,f),o.precession)*float2(1.,o.tilt);
    return o.centre+spin(p*o.span,f.camera.w);
}

// Highlight the five synodic cycles with a decorative petal outline, separate
// from the actual 13:8 tracks. Reuse the otherwise duplicate reverse chords.
float2 rosePoint(float age,constant Frame &f,Orrery o) {
    float angle=age*tau-.085*f.view.z;
    float2 p=.197*direction(angle)+.135*direction(-4.*angle);
    p=spin(p,o.precession)*float2(1.,o.tilt);
    return o.centre+spin(p*o.span,f.camera.w);
}

vertex ThreadVertex geometryThread(uint corner [[vertex_id]],uint strand [[instance_id]],
                                   constant Frame &f [[buffer(0)]]) {
    Orrery o=orrery(f);
    uint track=strand/\#(segments);
    uint index=strand%\#(segments);
    bool chord=index>=\#(arcs);
    uint next=(track+1)%uint(f.pathCount);
    float step=1./float(chord ? \#(chords) : \#(arcs));
    float age=(float(chord ? index-\#(arcs) : index)+(chord ? .5 : 0.))*step;
    float2 a=motifPosition(track,age,f,o);
    float2 b=motifPosition(chord ? next : track,chord ? age : age+step,f,o);
    bool rose=chord && track==1 && int(f.orbit.x)==\#(OrbitDesign.venus.rawValue);
    if (rose) {
        a=rosePoint(age,f,o);
        b=rosePoint(age+step,f,o);
    }
    float2 delta=b-a;
    float2 normal=float2(-delta.y,delta.x)/max(.0001,length(delta));
    float side=corner%2==0 ? -2. : 2.;
    float2 p=(corner<2 ? a : b)+normal*side;
    float decay=age/max(.001,f.orbit.z);
    float strength=(1.-smoothstep(.78,1.,decay))*(1.-.52*saturate(decay))*min(1.,f.orbit.z*50.);
    // A pair needs only one set of chords. Keep the interior of the binary paths open.
    if (rose) {
        strength=1.-smoothstep(.88,1.,decay);
        strength*=min(1.,f.orbit.z*50.);
    } else if (chord) {
        if (f.pathCount==2. && track==1) strength=0.;
        strength*=f.orbit.x==\#(OrbitDesign.binary.rawValue) ? .26 : .54;
    }
    float tint=rose ? .66 : float(chord && corner>=2 ? next : track)/(f.pathCount-1.);
    return {flightClip(p,f),float2(tint,side),strength,float4(2.)};
}

vertex BodyVertex geometryBody(uint corner [[vertex_id]],uint instance [[instance_id]],
                               constant Frame &f [[buffer(0)]]) {
    Orrery o=orrery(f);
    bool centre=instance==0;
    uint track=centre ? 0 : instance-1;
    int id=int(f.orbit.x);
    float2 point=centre ? o.centre : motifPosition(track,0.,f,o);
    uint material=centre ? uint(f.nucleus) : 9;
    if (!centre) {
        if (id==\#(OrbitDesign.venus.rawValue)) material=track+2;
        if (id==\#(OrbitDesign.solar.rawValue)) material=track+1;
        if (id==\#(OrbitDesign.binary.rawValue)) material=0;
    }
    float radius=centre ? (material==0 ? .044 : .068) : .015;
    if (material==6) radius=centre ? .061 : .013;
    if (id==\#(OrbitDesign.binary.rawValue)) radius=centre ? 0. : .035-.009*float(track);
    radius*=o.span;
    float2 delta=spin(o.centre-point,-f.camera.w);
    float2 light=centre ? float2(-.75,-.46) : delta/max(.001,length(delta));
    float extent=material==0 ? 4. : (material==6 ? 2.6 : 1.75);
    float2 local=float2(corner<2 ? -1. : 1.,corner%2==0 ? -1. : 1.)*extent;
    float2 pos=point+spin(local*radius,f.camera.w);
    return {flightClip(pos,f),local,light,max(.1,radius),1.,material};
}
"""#
}
