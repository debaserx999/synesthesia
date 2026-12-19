#version 460 core
#include <flutter/runtime_effect.glsl>

// One field, one camera, one exposure. See Continuum.uniforms for the ABI.
uniform vec2 uSize;
uniform float uTime;
uniform float uTravel;
uniform float uFlight;
uniform float uSilk;
uniform float uBass;
uniform float uMid;
uniform float uHigh;
uniform float uEnergy;
uniform float uBeat;
uniform float uFlux;
uniform float uWidth;
uniform float uIntensity;
uniform float uVelocity;
uniform float uFractal;
uniform float uFilament;
uniform float uChroma;
uniform float uVoid;
uniform float uPrism;
uniform float uShape;
uniform float uSeed;
uniform float uTension;
uniform float uRelease;
uniform float uAge;
uniform float uOrigin;
uniform float uEvent;
uniform float uSpread;
uniform float uBaseR;
uniform float uBaseG;
uniform float uBaseB;
uniform float uEdgeR;
uniform float uEdgeG;
uniform float uEdgeB;
uniform float uAccentR;
uniform float uAccentG;
uniform float uAccentB;
uniform float uFx;
uniform float uDynamic;
uniform float uDrive;
uniform float uDrift;
uniform float uFold;
uniform float uBreath;
uniform float uRipple;
uniform float uWave;
uniform float uOpening;
uniform float uRoll;
uniform float uSlide;
uniform float uPressure;
uniform float uKick;
uniform float uKickAge;
uniform float uPan;
uniform float uSide;
uniform float uAirPan;
uniform float uAirSide;
uniform float uDetails;
uniform float uPitch0;
uniform float uPan0;
uniform float uGain0;
uniform float uSlope0;
uniform float uTail0;
uniform float uPitch1;
uniform float uPan1;
uniform float uGain1;
uniform float uSlope1;
uniform float uTail1;
uniform float uPitch2;
uniform float uPan2;
uniform float uGain2;
uniform float uSlope2;
uniform float uTail2;
uniform float uTickPan0;
uniform float uTone0;
uniform float uTick0;
uniform float uLife0;
uniform float uSalt0;
uniform float uTickPan1;
uniform float uTone1;
uniform float uTick1;
uniform float uLife1;
uniform float uSalt1;
uniform float uTickPan2;
uniform float uTone2;
uniform float uTick2;
uniform float uLife2;
uniform float uSalt2;
uniform float uTickPan3;
uniform float uTone3;
uniform float uTick3;
uniform float uLife3;
uniform float uSalt3;
uniform float uThrust;
uniform float uSpace;
uniform float uPass;
uniform float uAccent;
uniform float uTrails;
uniform float uBow;
uniform float uEcho;
uniform float uPluck;
uniform float uRing;
uniform float uWake;
uniform float uMidPitch0;
uniform float uMidPan0;
uniform float uTailPan0;
uniform float uMidPitch1;
uniform float uMidPan1;
uniform float uTailPan1;
uniform float uMidPitch2;
uniform float uMidPan2;
uniform float uTailPan2;
uniform float uParallax;
out vec4 fragColor;

const float pi = 3.14159265;
const float tau = 6.28318531;
float sat(float a) { return clamp(a,0.,1.); }
float sq(float a) { return a*a; }
float line(float d, float w) { return w*w/(w*w+d*d); }
mat2 spin(float a) { float c=cos(a), s=sin(a); return mat2(c,s,-s,c); }
float event(float id) { return max(0.,1.-abs(uEvent-id)); }
float hash(vec2 p) {
    vec3 a=fract(p.xyx*vec3(.1031,.103,.0973));
    a+=dot(a,a.yzx+33.33);
    return fract((a.x+a.y)*a.z);
}
vec3 base() { return vec3(uBaseR,uBaseG,uBaseB); }
vec3 edge() { return vec3(uEdgeR,uEdgeG,uEdgeB); }
vec3 accent() { return vec3(uAccentR,uAccentG,uAccentB); }
vec3 dye(float s) {
    float zone=.5+.5*sin(s);
    vec3 ink=mix(base(),edge(),sq(zone));
    return mix(ink,accent(),sat(uSpread*smoothstep(.04,.89,-sin(s+.74))));
}
vec2 orbit(float z) {
    return vec2(.28,.19)*sin(z*vec2(.51,.37)+vec2(1.7,4.6)*uSeed)
         + vec2(.15,.13)*cos(z*vec2(.24,.58)+vec2(.21,2.2));
}

// Continuous polar folding: blending the projected wave, not taking modulo
// with a fractional fold count, keeps the back seam closed through a morph.
vec4 field(vec3 p, mat2 hinge, mat2 tilt, float fold, float evolve, float sheet) {
    float z=p.z;
    if (uVelocity>.0001) p.xy-=uVelocity*orbit(z);
    float rad=length(p.xy);
    // Twist by LOCAL depth. A change of lane weight must never rotate the
    // structure proportionally to the distance travelled since startup.
    float localZ=z-uFlight;
    float a=atan(p.y,p.x+.000001)+.16*localZ+.034*sin(.43*z+.2*uTime);
    a+=uVelocity*(.062*sin(z*.3)-.18*localZ)+uPrism*.03*sin(.58*z-.36*uTime);
    float sector=pi/fold;
    float lobe=abs(mod(a+sector,2.*sector)-sector);
    float next=pi/(fold+3.);
    float petal=abs(mod(a+next,2.*next)-next);
    lobe=mix(lobe,petal,evolve);
    float ripples=sin(3.*a+.9*z+.33*uTime)+.56*cos(5.*a-.66*z);
    vec2 crossSection=rad*vec2(cos(lobe),sin(lobe));
    // Hard kicks split individual facets along a travelling compression front.
    // Advect in local depth: no angular impulse or camera zoom on an attack.
    float shock=(.44+.56*uPressure)*uKick*line(localZ-9.*uKickAge,.81);
    float bore=1.46-.095*uBass+.22*cos(1.83*z+.14*uTravel)+shock*(.13+.19*cos(8.*a));
    float open=.5+.5*cos(.45*z+.35*uDrift);
    float lane=1.61+(.13+.15*open)*ripples+.12*sin(z*1.27)-.13*uBass+.66*open*open;
    bore=mix(bore,lane+.25,uVelocity)+.066*(uPluck*sin(3.*a+localZ)+uRing*cos(3.*a+localZ));
    lane+=.17*shock+.10*uThrust*sin(2.*a+.94*z);
    p.xy=crossSection-vec2(bore,0.);
    float depth=abs(mod(z+1.28,2.56)-1.28)-.64;
    p.z=depth*(1.+.7*uPrism);
    p.xz=tilt*p.xz;
    float scale=1., dist=4., seam=2., material=0., cavity=1.;
    // The same folded solid goes from hollow octahedral facets to an extruded
    // mirror labyrinth; the track pulls the folds into long longitudinal fins.
    for (int j=0;j<4;++j) {
        p=abs(p);
        if (p.y>p.x) p.xy=p.yx;
        if (p.z>p.x) p.xz=p.zx;
        if (p.z>p.y) p.yz=p.zy;
        vec3 q=p-vec3(.81+.10*uFractal,.23+.066*uShape,.16+.033*evolve);
        float prism=max(max(q.x,q.y),max(q.z,(q.x+q.y+q.z+.13)*.57735));
        float oct=(p.x+p.y+p.z-.88)*.57735;
        float crystal=mix(prism,max(oct,p.x-.68),.78*evolve);
        // Alternating vaulted and chamfered silhouettes. Carve an arch
        // through the principal solid so the next generation shows through.
        float portal=length(p.yz*vec2(.77,1.))-(.031+.13*sq(evolve));
        crystal=max(crystal,-portal*uFractal-.47*(1.-uFractal));
        crystal=max(crystal,(q.y+q.z+.048)*.7071);
        float cut=abs(prism+.033)-(.023+.02*uBass);
        float d=mix(crystal,cut,uPrism);
        d=mix(d,length(p*vec3(.64,1.,1.))-.417,.39*uFractal*sq(1.-evolve));
        // Let large bevelled slabs take over. Limit the tiny reflected facets
        // on dense passages; otherwise they turn into shimmering pixel noise.
        float slab=max(max(p.x-.76,p.z-.105),max(p.y-.26,p.x+.73*p.y-.82));
        float split=abs(p.x-.44+.19*p.y)-.029-.037*shock;
        float heavy=uPressure*(1.-uPrism);
        d=mix(d,max(slab,-split),heavy*.92);
        d+=heavy*.086*max(0.,float(j)-1.);
        if(d*scale<dist) {
            dist=d*scale;
            material=float(j)+.51*p.x;
        }
        float ridge=length(q.yz+vec2(.048,.017))+max(0.,q.x+.145);
        seam=min(seam,mix(ridge,abs(prism+.025),uPrism)*scale);
        cavity=min(cavity,length(p.yz));
        p-=vec3(.42-.06*evolve,.31,.12+.05*uShape);
        p.xy=hinge*p.xy;
        p.zx=tilt*p.zx;
        p*=2.16;
        scale*=.462963;
    }
    float rib=abs(depth)-.115-.065*sin(z*2.7+uTime);
    float fins=max(lane-rad-(.18+.76*open)*crossSection.y, rib);
    float chute=min(fins,lane-rad+.23*cos(7.*a-.65*z));
    // A hint of flight should curve the camera, not erase the tiny cavities
    // in the solid. Extrude the walls only as the tunnel becomes dominant.
    float stretch=smoothstep(.13,.96,uVelocity);
    dist=mix(dist,chute,stretch);
    seam=mix(seam,abs(.06-crossSection.y)+.17*abs(chute),stretch);
    if(uVoid>.0001) {
        // Corrugations and a wandering second mass shear the same bore.
        float vort=sin(3.*a-.76*uTravel+z)+.46*cos(7.*a+uTime-1.74*z);
        float shell=1.24+.22*vort+.15*sin(3.*z+2.*a)-rad;
        float membrane=abs(sin(4.6*z+4.*a-1.08*uTravel+.94*vort));
        dist=mix(dist,shell-.13*membrane,uVoid);
        seam=mix(seam,abs(shell)+.085*membrane,uVoid);
        material=mix(material,vort+membrane,uVoid);
    }
    // Collapse the *depth field* towards a moving rippled membrane. Both the
    // ray intersection and the normal flatten before the strands unspool.
    float plane=1.82-(z-uFlight)+.16*sin(rad*6.-uSilk*2.+a*2.);
    dist=mix(dist,plane,sheet);
    return vec4(dist,seam,material,cavity);
}

vec3 vault(vec2 uv,float film,float phase,float relief) {
    // Raised fibres push the ray intersection towards the rippled membrane
    // before the valleys. At either pole the extra displacement vanishes.
    float sheet=smoothstep(.135,.94,film+film*(1.-film)*(relief-.42));
    float evolve=.5+.49*sin(.083*uTime+phase+2.7*uShape+.86*uFold);
    mat2 hinge=spin(.68+.47*sin(.34*uTime+phase)+.19*uMid+.38*uPrism);
    mat2 tilt=spin(.32+.32*cos(.29*uTime+phase)+.15*uBass-.28*uVelocity);
    float fold=4.+floor(3.*uSeed);
    float z=uFlight;
    vec2 eye=uVelocity*orbit(z);
    vec2 forward=(uVelocity*orbit(z+3.4)-eye)/3.4;
    vec2 ray=(.60+.105*uVelocity+.021*uWidth+.14*sq(uThrust))*uv;
    vec3 ro=vec3(eye,z),rd=normalize(vec3(ray+forward,1.));
    float t=.095, glow=0., steps=0., eps=.001;
    vec4 h=vec4(0.);
    for(int i=0;i<54;++i) {
        h=field(ro+rd*t,hinge,tilt,fold,evolve,sheet);
        eps=max(.00074,t*.78/uSize.y);
        if(h.x<eps || t>13.) break;
        float ds=min(.86,h.x*(.52-.105*uVoid+.098*uVelocity));
        glow+=ds/(.0014+h.y*h.y);
        t+=ds;
        steps+=1.;
    }
    float light=.19*uTime+.24*t+phase;
    vec3 lamp=dye(light);
    vec3 fog=base()*.028+.014*edge();
    vec3 c=fog;
    vec3 p=ro+rd*t;
    if(h.x<=eps*2.2 && t<13.) {
        vec2 k=vec2(1.,-1.)*max(.0037,eps*1.45);
        vec3 grad=k.xyy*field(p+k.xyy,hinge,tilt,fold,evolve,sheet).x
                 +k.yyx*field(p+k.yyx,hinge,tilt,fold,evolve,sheet).x
                 +k.yxy*field(p+k.yxy,hinge,tilt,fold,evolve,sheet).x
                 +k.xxx*field(p+k.xxx,hinge,tilt,fold,evolve,sheet).x;
        vec3 n=grad*inversesqrt(max(1e-19,dot(grad,grad)));
        vec3 r=reflect(rd,n);
        float face=abs(dot(n,rd));
        float rim=pow(max(0.,1.-face),3.);
        float diffuse=.5+.5*dot(n,normalize(vec3(-.45,-.75,-.61)));
        float ao=exp(-steps*.019)*(.44+.56*smoothstep(.045,.24,h.w));
        float coat=light+h.z*1.47+2.84*face+.28*t;
        // Dichroic enamel: keep the dominant ink but allow a second hue
        // on the most grazing facets. Disabled for monochrome/fixed colour.
        float iridescence=smoothstep(.0,.12,uSpread)*uFractal;
        vec3 tint=mix(dye(coat),accent(),.75*iridescence*sq(1.-face));
        float sky=dot(r,vec3(.48,.64,.6));
        float glint=line(abs(sky)-.57,.032)+.58*pow(abs(sky),24.);
        float band=r.z+.23*sin(7.*r.x+.46*uTime)+.15*r.y;
        glint+=.85*line(band,.051)+.57*line(abs(band)-.16,.009);
        vec3 foil=mix(dye(coat+1.36),accent(),iridescence*smoothstep(.56,.96,sin(coat+band*2.)));
        vec3 chrome=(foil+.18)*(1.6*glint+.74*rim);
        chrome+=(.27+dye(coat-1.4))*line(abs(band)-.16,.015)*iridescence;
        vec3 enamel=(.024+tint*.66)*(.065+.61*diffuse*diffuse);
        float hard=uPressure*uFractal;
        c=(chrome*(1.-.49*hard)+enamel)*ao;
        float shock=line(t-9.*uKickAge,.81)*uKick*(.48+.52*hard);
        c+=(edge()+.25)*shock*(.16+.81*rim+.28*diffuse);
        c+=(lamp+.18)*line(h.y,.0015)*(1.3+1.85*uHigh+2.*uFlux);
        // Racing lines are engraved in the displaced wall, not a skybox.
        vec2 lane=p.xy-orbit(p.z);
        float a=atan(lane.y,lane.x+.000001)+.24*sin(p.z*.58)+.064*p.z+.17*sin(uDrift+.55*p.z);
        float s=a*14./tau+.22*sin(3.*a+sin(p.z*.27));
        float rId=hash(vec2(mod(floor(s),14.),uSeed));
        float x=fract(s)-.5+(rId-.5)*.32;
        float pulse=.5+.5*cos(p.z*2.76+6.*rId-.66*uTravel);
        vec3 neon=mix(dye(9.*rId+.4*sin(p.z*.63)),accent(),smoothstep(.04,.14,uSpread)*smoothstep(.12,.67,sin(2.*a+.11*p.z)));
        vec3 mask=neon*(.035+.31*line(x,.115)+.12*line(abs(x)-.16,.009));
        mask+=(neon+.38)*line(x,.016+.014*rId)*(1.1+pulse+uHigh);
        mask+=neon*line(fract(p.z*.71)-.5,.009)*(.26+uFlux);
        c=mix(c,.145*c+mask*(.37+2.21*sq(rId))*(.49+1.2*pulse),uVelocity);
        c=mix(c,fog,1.-exp(-(.12-.097*max(uVelocity,.86*uThrust))*t*t));
    }
    c+=(lamp+.032)*glow*(.00063+.00055*uEnergy+.00087*uBeat)*exp(-.14*t*t);
    float debris=max(uVelocity,.76*smoothstep(.18,.87,uThrust));
    if (debris>.001) {
        // Slice a stream of rotating glass scales at fixed world distances.
        // Unlike a screen-space speed overlay, they slip behind the bore.
        float start=floor(z/.94);
        for(int i=1;i<=13;++i) {
            float id=start+float(i), plane=id*.94, depth=plane-z;
            float distance=depth/rd.z;
            if(distance>t+.05) break;
            vec2 track=eye+rd.xy*distance-orbit(plane);
            float theta=atan(track.y,track.x+.00001);
            float cell=theta*15./tau+.31*plane+sin(.38*plane+uDrift);
            vec2 key=vec2(mod(floor(cell),15.),id);
            float v=hash(key), w=hash(key+.38);
            vec2 q=vec2(fract(cell)-.5,length(track)-.78-w*1.04);
            q=spin(.51*sin(id+uDrift))*q;
            q/=vec2(.018+.081*sq(w),.056+.34*sq(v));
            float sd=abs(q.x)+abs(q.y);
            float fade=smoothstep(.16,1.22,depth)*exp(-.13*depth)*smoothstep(.0,.4,t-distance);
            float spec=.14+.65*step(0.,q.x)+.36*step(.0,q.y);
            float facet=spec*(1.-smoothstep(.88,1.16,sd))+.91*line(sd-1.,.092);
            c+=debris*fade*(dye(17.*v)+.22)*facet*(.36+1.04*uHigh+1.02*uFlux);
        }
    }
    vec2 origin=ray+forward-uVelocity*(orbit(z+6.4)-eye)/6.4;
    float d=dot(origin,origin);
    c+=(edge()+.21)*(.002+.0025*uBass+.008*uVelocity)/(.009+.009*uVelocity+d);
    // Prism's log-polar folds follow the same chamber as the 3D mirror faces.
    if(uPrism>.001) {
        float rad=max(.0001,length(uv));
        float zoom=log(rad)-.265*uTravel;
        float ang=atan(uv.y,uv.x+.000001)+.024*sin(2.*zoom+.16*uTime);
        float wedge=pi/fold;
        float other=pi/(fold+2.);
        float next=abs(mod(ang+other,2.*other)-other);
        ang=mix(abs(mod(ang+wedge,2.*wedge)-wedge),next,smoothstep(.21,.79,evolve));
        vec3 foil=vec3(0.);
        for(int i=0;i<4;i++) {
            float l=float(i), age=fract(zoom*.53+.25*l);
            float f=sq(smoothstep(.12,.49,age)*(1.-smoothstep(.52,.91,age)));
            vec2 v=exp((age-.5)*1.95)*vec2(cos(ang),sin(ang));
            v-=vec2(1.+.075*uBass,.15+.065*sin(phase+.32*uTime+l));
            float e=1., heat=0.;
            for(int j=0;j<4;j++) {
                v=spin(.11*uTime+l*1.9+float(j)*.81+.17*uMid)*abs(v);
                v=v*1.32-vec2(.34,.24+.048*sin(.35*uTime));
                e=min(e,abs(v.x-.32*v.y));
                heat+=.45*sin(5.*v.x+2.*v.y);
            }
            float ir=.5+.5*cos(13.*v.y+heat*3.+.32*uTime);
            float fire=.006/(.008+e);
            float cut=smoothstep(-.01,.01,v.y+.31*v.x);
            foil+=f*(dye(heat*2.+.69*l+phase)*(fire*(1.+uBeat)+cut*(.14+.55*ir+pow(ir,12.)*(.35+uHigh)))
                  + (edge()+.36)*sq(fire)*1.45);
        }
        c*=1.-uPrism*.9;
        c+=foil*uPrism*2.24*smoothstep(.04,.23,rad);
    }
    return c;
}

// A pair of moving gravity wells shared by the projection and glowing gas.
vec2 bend(vec2 p, vec2 centre, float mass, float spinRate) {
    vec2 v=p-centre;
    float r=dot(v,v);
    return centre+spin(spinRate/(1.+5.5*r))*v*(1.-mass/(.046+r));
}
vec3 corona(vec2 p,float t) {
    float r=length(p), a=atan(p.y,p.x+.00001);
    float lens=.248+.045*sin(.84*t)+.027*uBass;
    float d=r-lens;
    float phase=3.*a-2.*t;
    float swash=sin(3.*a+4.*r-1.34*t)+.38*cos(7.*a-1.46*t);
    float spiral=.5+.5*cos(4.*a+13.*log(r+.08)-3.*t+.96*swash);
    float w=.61+.11*swash+.09*spiral;
    float g=abs(r-w);
    float l=pow(.5+.5*cos(23.*g+swash*3.-2.*t),3.);
    vec3 ink=dye(2.*a+sin(phase)*.32+2.*swash+t);
    vec3 plasma=ink*(.11+1.65*spiral*spiral+.43*l)*line(g,.143);
    plasma+=(ink+.22)*line(g,.009)*(.38+.74*uFlux);
    plasma+=(edge()+.25)*(.62*line(d,.013)+.15*line(d,.055));
    return plasma;
}

// A continuous coordinate map from folded glass threads to whorls of ink.
// The thread parameter becomes a pigment contour; no outgoing image exists.
vec4 fabric(vec2 uv,float film,float phase) {
    float ink=uChroma/max(.0001,film);
    float t=uSilk;
    vec2 p=uv*.5;
    vec2 centre=vec2(.31*sin(.53*t+phase-1.2),.087*cos(.91*t+phase));
    vec2 v=p-centre;
    float torque=1.76+.89*sin(.54*t+phase+.29*uBreath)+.084*uBass;
    float wind=torque*exp2(-dot(v,v)*6.2)+.22*sin(.62*t+phase);
    p=centre+spin(wind)*v;
    p.y+=.052*sin(3.13*p.x+.7*t+phase);
    // Delayed quadrature of a driven spring: an onset sends a small wave
    // along the fabric rather than moving all of the strands at once.
    float arc=4.8*p.x+.47*sin(.83*t+2.*p.y);
    p.y+=(1.-ink)*(.046*(uRipple*cos(arc)+uWave*sin(arc))
        +.057*(uPluck*sin(arc)+uRing*cos(arc))+.036*uBow*sin(2.5*arc));
    p=bend(p,-centre.yx+vec2(.19,-.17),0.,-ink*(3.3+.95*cos(.56*t)));
    p=bend(p,vec2(-.35,.27*cos(t*.58)),0.,ink*(3.8+.46*sin(.69*t)));
    float amount=ink*.146;
    vec2 ph=vec2(t*.72+phase,-t*.57);
    float freq=5.;
    for(int j=0;j<6;j++) {
        p+=amount*sin(p.yx*freq+ph);
        ph=ph.yx*vec2(-1.03,1.07)+vec2(3.72,1.61);
        amount*=.426; freq*=1.94;
    }
    vec3 c=vec3(0.);
    float relief=0.;
    for(int i=0;i<4;++i) {
        float k=float(i);
        float x=p.x;
        float turn=3.5*x-.58*t+.32*phase+1.38*k;
        float sweep=sin(2.7*x+.48*t+phase*.43-k);
        float cant=sin(turn+.76*sweep);
        float twist=sin(5.6*x-t+.4*k+phase);
        float axis=(.1+.017*uBass)*sweep+.067*twist+.062*sin(3.8*x+k*2.1+.34*t)+.024*k;
        float fan=.5+.5*cos(2.86*x+.67*t+.55*phase+.9*k);
        float radius=(.108+(.242+.076*uWidth)*fan)*sqrt(.0025+cant*cant);
        radius+=ink*(.128+.09*sin(2.3*x+2.65*k+.65*t));
        float y=p.y-axis+ink*(k-1.5)*.249;
        float gap=abs(y)-radius;
        float f=clamp(y/radius,-1.,1.);
        float proj=.72*f+.28*asin(f)*.63662;
        float id=(29.-k*3.1)*(proj+.076*sin(2.7*proj+turn)+.015*sin(7.*proj-twist+k+.59*t));
        float coverage=min(1.,(29.-k*3.)*(1.25+.48*abs(cant)+ink*4.)/(radius*uSize.y));
        float fibre=exp2(-2.2*sq(fract(id+.5)-.5)/(.001+coverage*coverage*.49));
        fibre=mix(fibre,.57,smoothstep(.43,.91,coverage));
        float shine=.5+.5*cos(1.19*id+9.*x-3.5*t+phase+k);
        float veins=.5+.5*sin(12.*proj+2.1*twist+5.*p.x-.84*t);
        relief=max(relief,(1.-smoothstep(-.074,.088,gap))*(.5+.5*veins));
        relief=max(relief,line(gap,.024));
        float pulse=.5+.5*sin(6.4*x+2.5*proj-1.7*t+phase-2.8*k);
        float colour=3.*x+2.1*proj+t-k*1.9+phase;
        vec3 tint=dye(colour);
        float e=abs(gap);
        float outline=.32*exp2(-e*69.)+.47*exp2(-e*275.)+1.66*exp2(-e*uSize.y*.98);
        float glaze=.094*exp2(-e*18.)+.013*exp2(-abs(y)*33.)/(.021+radius);
        float core=(.093+fibre*(.24+.32*shine+.19*pow(shine,12.)*uHigh));
        core=mix(core,.26+.92*sq(veins)+.36*pow(veins,11.),ink);
        core*=1.-smoothstep(-.002,.002,gap);
        float focus=.059/(.019+radius);
        float light=(.26+1.23*pulse*pulse+.53*focus)*(1.-.18*k);
        vec3 rim=mix(tint,edge()+.13,.54);
        vec3 thread=light*(tint*(core+glaze)+rim*(outline*(.21+.86*pulse*pulse)+.62*focus*core));
        // Pigment occludes the layer below; filaments transmit it.
        c=c*(1.-ink*.96*(1.-smoothstep(-.02,.01,gap)))+thread;
    }
    return vec4(c*(1.42+.62*uEnergy),relief);
}

vec2 sourceOfInk(float seed) {
    return vec2(.63,.34)*sin(vec2(4.2,7.6)*seed+vec2(1.,3.2));
}

// Ink is opaque, not additive light. Work in the expanding material's space:
// a curling front splits into fingers, with detached beads travelling farther.
vec3 ejecta(vec3 under,vec2 p,float age,float seed,float gain) {
    vec2 source=sourceOfInk(seed);
    float s=1.-exp(-2.35*age);
    vec2 q=(p-source)/(.12+.88*s);
    float fade=smoothstep(.0,.085,age)*exp(-.56*age)*(1.-smoothstep(1.18,2.55,age));
    vec2 h=q;
    float amp=.142;
    for(int i=0;i<5;++i) {
        h=spin(.92)*h;
        q+=amp*sin(h.yx+vec2(2.1,-3.2)*seed+.76*age);
        h=h*2.18+sin(h.yx)+q*.68;
        amp*=.491;
    }
    float r=length(q);
    float a=atan(q.y,q.x+.000001)+.29*r+.18*sin(6.*r+seed*9.-age);
    float swirl=.32*sin(3.*a+seed*6.)+.27*cos(7.*a-seed*12.)+.12*sin(13.*a);
    float fork=.10*sin(23.*a+3.*r+swirl)+.046*cos(43.*a-4.*r);
    float front=1.04+swirl+fork+.026*sin(97.*a+2.*r);
    float gap=r-front;
    float vein=sin(13.*gap+3.4*swirl+1.5*cos(9.*a-.91*age));
    float thickness=.56+.29*swirl+.18*vein;
    float body=max(gap,-gap-thickness-.15+.34*s);
    float mask=1.-smoothstep(-.042,.032,body);
    float gloss=.46*line(body+.041,.018)+.97*line(gap,.009);
    float bead=0.;
    for(int i=0;i<3;++i) {
        float k=float(i), n=31.+k*37.;
        float cell=(a/tau+.5)*n+8.57*k;
        vec2 key=vec2(mod(floor(cell),n),seed+4.2*k);
        float speed=.76+1.63*hash(key);
        float size=(.12+.32*sq(hash(key+1.7)))*tau/n;
        vec2 v=vec2((fract(cell)-.5)*tau/n,(r-speed)/speed);
        v.y*=.48+.41*s;
        float d=length(v)/size;
        bead=max(bead,1.-smoothstep(.72,1.22,d));
        gloss+=.64*line(d-.75,.2)*(1.-smoothstep(-.6,.42,v.y/size));
    }
    float band=3.*a+swirl*1.8+gap*.82+seed*18.;
    vec3 ink=dye(band+.52*vein);
    vec3 hue=.5+.5*cos(vec3(0.,2.1,4.2)+band);
    ink=mix(ink,hue*hue,smoothstep(.20,.68,uSpread));
    float coverage=sat(gain*fade*max(mask,bead));
    vec3 paint=ink*(1.16+.77*vein+.55*bead+.24*cos(37.*gap+2.7*vein));
    return mix(under,paint,coverage)+(ink+.23)*gloss*fade*gain;
}

// A single finite shell in logarithmic polar coordinates. Each turn ends at
// exactly the next turn's beginning. Model the folded lip, fine ribs and the
// reflection in the membrane in the same coordinates, including during bloom.
vec3 nacre(vec2 p, float radius, out float relief) {
    vec2 v=p/radius;
    float unfurl=.5+.5*sin(.68*uBreath+.38*uSilk+2.1*uShape);
    // Spiral -> standing-wave petals -> intertwined shells. Angles at the
    // seam differ by a whole turn; each closed mode uses integer harmonics.
    float resonance=smoothstep(.27,.77,.38*uChroma+.36*uPrism+.34*uFractal+.44*uHigh+.23*uSide);
    float knot=smoothstep(.34,.94,.36*uFilament+.29*uWidth+.27*uMid+.05*uSlide+.22*sin(.5*uBreath));
    float closed=max(resonance,knot);
    v+=vec2(.075,-.026)*(1.-closed);
    float a=atan(v.y,v.x+.000001)+pi;
    float r=length(v);
    // Bow and delayed response bend opposite sides of the same membrane.
    // Warp angle locally; neither the camera nor the whole shell rotates.
    float bridge=sin(2.*a+3.*r)*uPluck+cos(2.*a+3.*r)*uRing;
    a+=.27*bridge+.19*(uBow-uEcho)*sin(3.*a-4.*r);
    a=mod(a,tau);
    float pixel=2./(uSize.y*radius);
    float breath=sin(uBreath*.88+uSeed*3.);
    float pitch=.137+.026*breath+.026*uFractal;
    vec3 light=vec3(0.);
    relief=0.;
    for (int i=0;i<4;++i) {
        float arc=a+float(i)*tau;
        float s=arc-1.37;
        float layer=float(i);
        float rho=.78*exp(-pitch*s);
        float lift=uRipple*cos(2.6*s)+uWave*sin(2.6*s);
        float gate=smoothstep(0.,1.84,s)*(1.-smoothstep(15.,22.,s));
        float bend=sin(s*1.8-.64*uSilk)+.63*sin(.9*s+.41*uTime+uSeed*tau);
        float phase=(9.+floor(4.*uSeed))*s+.95*bend+.55*sin(2.2*s+.47*uTime)+.66*uSlide;
        float node=sin(3.*a+.39*uBreath+layer*1.35);
        float tide=cos(5.*a-.31*uSilk+.63*node+layer*.48);
        float stringWave=uBow*sin(2.*s+.9*lift)+uEcho*cos(3.*s-1.7*bend);
        float voice=uSlide*cos(2.*a+.7*layer)+uPan*sin(a)+.88*bridge;
        float ridge=sin(6.*a+.77*node+.72*layer+uMid);
        float sway=sin(2.*a+uBreath*.63+layer*1.46);
        float bell=.57-.075*layer+.21*node+.065*tide+.075*ridge*uMid;
        float loop=.56+.245*sway+.102*sin(3.*a-.66*uSilk+.84*layer)+.032*tide;
        float wave=cos(4.*a+.65*layer)*uRipple+sin(4.*a+.65*layer)*uWave;
        float ring=mix(bell,loop,knot)+.073*wave+.10*voice
            +.136*(uBow*sin(3.*a+layer)+uEcho*cos(2.*a-1.3*layer));
        // Displace each section independently; the bounding axes stay fixed.
        float lobe=sin(phase+.82*uMid+lift)+.52*cos(2.*s-uBreath);
        float petal=.5+.5*cos(phase);
        float crest=pow(petal,.6+.83*uFractal);
        float tilt=sin(.87*s+.47*uBreath+.7*bend);
        float core=rho*(1.+.107*bend+.118*lift+(.026+.09*unfurl)*lobe+.12*voice+.24*stringWave);
        float width=rho*(.095+.18*crest+.073*tilt+.074*lift+.065*uMid+.042*uChroma+.065*unfurl)*gate;
        // When joining a finite helix into closed orbits, use a smooth
        // cross-seam neighbourhood for the open lip, never an atan cut.
        float join=smoothstep(0.,.52,min(a,tau-a));
        float weld=mix(closed,1.,(1.-join)*smoothstep(0.,.22,closed));
        core=mix(core,ring,weld);
        width=mix(width,.036+.102*sq(.5+.5*tide)+.026*sq(wave)+.037*(1.-knot),weld);
        width=max(.001,width);
        gate=mix(gate,1.-.13*layer,weld);
        // Interpolate the phase offset only. The angular carrier must keep
        // integer winding, otherwise the folds race around during a morph.
        float carrier=(9.+floor(4.*uSeed))*s;
        phase=carrier+mix(phase-carrier,2.*ridge+1.2*sway+.71*tide,weld);
        phase+=1.3*bridge+1.1*mix(stringWave,uBow*node+uEcho*tide,weld);
        tilt=mix(tilt,node,weld);
        bend=mix(bend,tide,weld);
        crest=mix(crest,.5+.5*sway,weld);
        float dist=r-core;
        float h=dist/max(width,pixel);
        float edgeD=abs(dist)-width;
        float face=1.-smoothstep(-pixel,pixel,edgeD);
        float q=clamp(h,-1.,1.);
        float fold=phase+.87*sin(phase+.74*tilt)+q*(2.1+1.2*tilt)+.8*bend;
        float streak=.5+.5*cos(fold);
        float pearl=.5+.5*sin(2.*q+tilt+.55*sin(phase));
        float aa=smoothstep(2.,17.,width/pixel);
        float groove=sin(34.*q+3.*sin(fold)+4.*s);
        float fibre=aa*pow(.5+.5*groove,5.);
        float pulse=.5+.5*cos(s+2.*q-1.7*uSilk+weld*(node+layer));
        float shine=pow(streak,8.)*(.09+.53*pearl)+.37*pow(pearl,10.);
        float veil=.026+.09*sq(streak)+.16*fibre*(.24+pearl)+shine;
        float glint=line(edgeD,.55*pixel+.0025*rho)+.16*line(edgeD,3.*pixel+.014*rho);
        float thread=line(dist-.62*width*sin(fold*.49+.6*uTime),pixel*.62+.001);
        vec3 pigment=dye(s+weld*(tide+layer)+.96*tilt+.88*q+.6*uTime);
        vec3 rim=mix(pigment,edge()+.17,.48+.33*crest);
        float spark=pow(pulse,6.)*(uBeat+.7*uFlux+1.2*abs(uSlide));
        float lamp=.42+.43*crest+.67*sq(pulse)+1.26*spark+1.64*abs(bridge)*pearl;
        float depth=gate*mix(smoothstep(.035,.22,rho),.74,weld);
        light+=depth*lamp*((pigment+.055)*face*veil+rim*(glint*(.26+.69*pearl)+.12*thread));
        relief=max(relief,depth*face*(.32+.68*streak));
    }
    return light;
}

// XY is a displacement in the common optical field; Z is local radiance.
// Release energy on the moving front, never as an isolated star sprite.
vec3 impulse(vec2 p,float pan,float tone,float gain,float age,float salt) {
    if(age>.72 || gain<.03) return vec3(0.);
    float x=1.15*pan+(.76-1.52*salt)*max(0.,1.-2.8*abs(pan));
    vec2 d=p-vec2(x,.52-1.04*tone+.28*sin(salt*32.));
    float r=length(d);
    if(r>1.35) return vec3(0.);
    float front=1.18*(1.-exp(-3.7*age));
    float wave=gain*exp(-5.8*age)*smoothstep(.0,.04,age);
    wave*=line(r-front,.09+.12*age)*(1.-smoothstep(.95,1.35,r));
    return vec3(-.039*wave*d/(.12+r),wave);
}
vec3 response(vec2 p) {
    vec3 force=impulse(p,uTickPan0,uTone0,uTick0,uLife0,uSalt0)
              +impulse(p,uTickPan1,uTone1,uTick1,uLife1,uSalt1)
              +impulse(p,uTickPan2,uTone2,uTick2,uLife2,uSalt2)
              +impulse(p,uTickPan3,uTone3,uTick3,uLife3,uSalt3);
    float wake=uAirPan-uWake;
    vec2 v=p-vec2(.82*uPan+.35*uAirPan,.35*uBow);
    float sweep=exp(-2.4*dot(v,v));
    force.xy+=sweep*(vec2(-.137*wake,.064*uRing)+.09*v*abs(uPan));
    force.z+=sweep*(.5*abs(wake)+.67*abs(uAirPan));
    return force;
}

// A brush follows three measured (pan,pitch) locations, not a rigid figure.
// The old stroke flows out with the current; new ink grows at the leading end.
vec3 stroke(vec2 p,float slot,vec2 head,vec2 middle,vec2 tail,float slope,float gain) {
    if(gain<.018) return vec3(0.);
    float lane=slot-1.;
    float strength=sat(.91*abs(slope)+length((head-tail)*vec2(.8,3.)));
    vec2 shift=vec2(.46*lane,.69+.19*lane);
    vec2 axes=vec2(1.09,-1.38);
    float angle=.57*uSilk+slot*2.15;
    vec2 a=shift+tail*axes, b=shift+middle*axes, c=shift+head*axes;
    a+=vec2(-.46-.38*strength,.31*slope+.13*sin(angle))+.39*uThrust*a;
    b+=vec2(-.24,.16*cos(angle+3.*strength)+.11*uEcho)+.11*uThrust*b;
    c+=vec2(.036*uAirPan,-.11*slope);
    if(length(p-c)>length(a-c)+length(b-c)+.25) return vec3(0.);
    float best=9., along=0.;
    vec2 start=a;
    for(int i=1;i<=6;++i) {
        float t=float(i)/6.;
        vec2 end=mix(mix(a,b,t),mix(b,c,t),t);
        end.y+=t*(1.-t)*(.19*sin(angle+5.*t)+.34*uPluck);
        vec2 v=end-start;
        float f=sat(dot(p-start,v)/max(.000001,dot(v,v)));
        vec2 rel=p-start-f*v;
        if(dot(rel,rel)<best) { best=dot(rel,rel); along=t+(f-1.)/6.; }
        start=end;
    }
    float brush=along*(1.-along)*4.;
    float d=sqrt(best), width=1.28/uSize.y+.004*strength*brush;
    float wet=brush*line(d,width)+.15*brush*line(d,width*5.);
    float filament=line(d-(.008+.021*strength)*brush,width*.57);
    return (dye(angle+along*2.)+.17)*gain*(.08+2.05*strength)*(wet+.36*brush*filament);
}

// Project independent depth strata along a stable vanishing point. Each
// band travels outward in log radius. Radial streaks lengthen with speed.
vec3 sky(vec2 p) {
    float side=clamp(p.x*2.,-1.,1.);
    float air=(.09+uAirSide)*sat(.63+side*uAirPan*1.6);
    float wing=.45+.47*uSide+.26*air;
    vec2 q=p-vec2(.31*uPan,.04*uSlide);
    float contour=length(q*vec2(.73,1.))-wing;
    float a=atan(q.y,q.x+.00001);
    float billow=.15*sin(a*3.+uSilk)+.067*cos(a*5.-uTime);
    vec3 mist=mix(base(),edge(),.46)*air*line(contour-billow,.16)*.12;
    vec2 cells=(p+vec2(.017*uTime,.044*uSilk))*14.;
    float rnd=hash(floor(cells));
    vec2 pt=fract(cells)-vec2(.24+.52*rnd,.5+.25*sin(16.*rnd+uTime));
    float sun=pow(.5+.5*sin(rnd*71.+uTime*2.5),4.);
    mist+=(edge()+.17)*air*sun*line(length(pt),.024+.046*sq(rnd))*line(contour-billow,.33);
    float rad=max(.002,length(p));
    float az=atan(p.y,p.x+.000001)/tau+.5;
    if(uParallax<.001) return mist;
    float path=log(rad);
    float depth=smoothstep(.06,.45,rad);
    float streak=0.;
    for(int i=0;i<3;++i) {
        float k=float(i), sectors=93.-k*23.;
        vec2 cell=vec2(az*sectors+19.1*k, (path-uFlight*(.29+.51*k))*(3.7-.71*k));
        vec2 key=vec2(mod(floor(cell.x),sectors),floor(cell.y)+173.*k);
        float id=hash(key);
        vec2 offset=fract(cell)-vec2(.18+.64*id,.28+.44*hash(key+.53));
        float w=(.008+.011*id+.004*k)/max(rad,.34);
        float run=.18*(.36+.32*k)*sq(uThrust)*(.42+.58*id);
        float star=line(offset.x,w)*line(offset.y,.006+w*.23+run);
        star*=1.-smoothstep(.19,.28,abs(offset.y));
        streak+=star*sq(id)*(.25+.55*k+.44*uKick);
    }
    return mist+uParallax*depth*streak*(edge()+.21)*(.17+air+.68*uSpace+1.26*uThrust);
}

void main() {
    vec2 uv=spin(uRoll)*((2.*FlutterFragCoord().xy-uSize)/uSize.y);
    vec3 fieldMotion=vec3(0.);
    if(uTrails>.001) fieldMotion=response(uv)*uTrails;
    uv+=fieldMotion.xy;
    float wave=line(length(uv)-3.7*uKickAge,.24)*uKick;
    uv*=1.-.047*wave-.029*uAccent;
    float phase=uSeed*tau;
    float film=uFilament+uChroma;
    float t=.61*uTravel+.37*uTime+phase;
    float implosion=event(0.)*uRelease;
    float gravity=event(7.)*uRelease;
    float dimension=event(4.)*uRelease;
    float r=length(uv);
    // Open from the ridges, not by scaling a fullscreen picture. The shell
    // remains a stable point of fixation until the music fills the frame.
    float open=smoothstep(.20,.86,uOpening);
    float radius=.62+.24*uOpening+.42*open+.022*sin(uBreath)+.024*uRipple+2.75*uPass;
    float relief=0.;
    vec3 shell=vec3(0.);
    float passage=smoothstep(.01,.21,uPass)*(1.-smoothstep(.32,.69,uAge));
    if ((open<1. || passage>0.) && r<2.2*radius) shell=nacre(uv,radius,relief);
    float membrane=max(1.-smoothstep(.34,.91,open),passage)*(1.-smoothstep(.12,.93,uSpace));
    membrane*=mix(1.,smoothstep(.12+uPass*.95,.22+uPass*1.3,r),passage);
    vec3 haze=(base()+.034)*.024*exp(-3.*r*r/(radius*radius));
    vec3 c=vec3(0.);
    float aperture=.17+.42*open+1.7*open*open+.16*relief+1.6*uPass;
    float window=smoothstep(.0,.75,open)*mix(1.-smoothstep(.58*aperture,aperture,r),1.,smoothstep(.82,1.,open));
    if (window>0.) {
        vec2 p=uv*(1.+.055*uTension*uTension-.055*implosion-.034*dimension);
        p*=1.+.13*membrane*relief;
        vec2 well=vec2(.37*sin(.55*t),.21*cos(.77*t));
        vec2 satellite=vec2(.84*cos(.69*t),.48*sin(.74*t));
        p=bend(p,satellite,.061*uVoid,.94*uVoid);
        p=bend(p,well,.095*uVoid+.032*gravity,.36*uVoid);
        p+=.019*dimension*sin(p.yx*6.+t);
        if(uAge<2.55 && uChroma>.0001) {
            // Displace the liquid itself, not just the colour on its surface.
            vec2 delta=uv-sourceOfInk(uOrigin);
            float front=1.3*(1.-exp(-2.35*uAge));
            float wave=line(length(delta)-front,.31)*front*exp(-1.37*uAge);
            p-=.38*uFx*uChroma*wave*spin(.54)*delta;
        }
        // As the vault flattens, unroll its sectors onto curved coordinates.
        float bridge=4.*film*(1.-film);
        p.y+=bridge*.085*sin(3.*p.x+uSilk);
        vec4 silk=vec4(0.);
        if(film>.0001) {
            float a=atan(p.y,p.x+.000001);
            float pleat=sin((4.+floor(3.*uSeed))*a+uFold+.52*r);
            p=spin(.038*bridge*pleat)*p;
            silk=fabric(p,film,phase);
            p*=1.+bridge*.13*(silk.w-.45);
        }
        if(film<.9999) c=vault(p,film,phase,silk.w);
        if(uVoid>.0001) {
            float d=length(uv-well);
            c*=1.-.67*uVoid;
            c+=uVoid*(corona(uv-well,t)+.52*corona((uv-satellite)*2.25,-t));
            c*=mix(1.,smoothstep(.155,.26,d)*smoothstep(.043,.115,length(uv-satellite)),uVoid);
        }
        if(film>.0001) {
            // The same ridge that bends the solid is the moving boundary of
            // its new material. Expose the creases first, then open the gaps.
            float boundary=.68-.43*silk.w+.074*sin(4.*p.x+3.*p.y+.67*uSilk);
            float coat=smoothstep(boundary-.15,boundary+.15,film);
            c=mix(c,silk.rgb*(1.+bridge*min(c,vec3(1.))),coat);
            c+=edge()*.19*bridge*line(film-boundary,.024);
        }
    }
    c=c*window*(1.-smoothstep(.56,.99,uSpace))+(shell+haze)*membrane;
    float spray=(.12+1.19*uChroma+.84*event(2.))*uFx;
    if(uAge<2.55 && spray>.001) c=ejecta(c,uv,uAge,uOrigin,spray);
    float glint=event(6.)*uRelease;
    c+=edge()*glint*(.07+.23*exp(-2.1*r*r));
    // Reflections stay on the existing material; in empty space waves light
    // the stereo dust instead. No overlaid fireworks or frozen snapshots.
    float hit=fieldMotion.z+.75*wave;
    c+=hit*(.92*c+.48*edge()*sqrt(max(c,vec3(0.))));
    if(uDetails>.001) c+=uDetails*sky(uv)*(1.+2.4*hit);
    if(uTrails>.001) {
        vec3 ink=stroke(uv,0.,vec2(uPan0,uPitch0),vec2(uMidPan0,uMidPitch0),vec2(uTailPan0,uTail0),uSlope0,uGain0)
                +stroke(uv,1.,vec2(uPan1,uPitch1),vec2(uMidPan1,uMidPitch1),vec2(uTailPan1,uTail1),uSlope1,uGain1)
                +stroke(uv,2.,vec2(uPan2,uPitch2),vec2(uMidPan2,uMidPitch2),vec2(uTailPan2,uTail2),uSlope2,uGain2);
        c+=uTrails*ink*(.66+relief+.61*hit);
    }
    float negative=event(5.)*uRelease*uDynamic;
    c=mix(c,vec3(dot(c,vec3(.299,.587,.114)))*1.4,negative);
    float contrast=1.-.47*uTension*uTension+.53*uRelease+.21*uAccent;
    float gain=uIntensity*(.98+.41*uEnergy+.06*uBeat+.08*uDrive)*contrast;
    c*=gain/(1.+.23*r*r);
    c=1.-exp(-max(c,vec3(0.)));
    fragColor=vec4(pow(c,vec3(.80)),1.);
}
