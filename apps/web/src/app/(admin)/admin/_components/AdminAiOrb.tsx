'use client';

import { useEffect, useRef, useState } from 'react';

/* 푸리링 구슬(261226 사장 "시리 그래픽") — 다섯 빛이 물감처럼 섞여 흐르고, 가운데를 흰 물결 두 줄이 지나간다. 둘레엔 옅은 빛무리.
   시리의 결만 참고해 직접 짠 셰이더 — 애플 그림은 쓰지 않는다. 앱·맥(FTPuriring.swift)과 같은 식이니 같이 고칠 것 */
const FRAGMENT = `
precision highp float;
uniform float time;
varying vec2 vUv;
vec2 spot(float i, float t) {
  float a = i*1.2566 + t*(0.55 + 0.09*i);
  return vec2(cos(a), sin(a*0.9 + i)) * (0.52 + 0.14*sin(t*0.8 + i*2.1));
}
void main() {
  vec2 p = (vUv * 2.0 - 1.0) / 0.78;
  float r = length(p);
  float t = time;
  vec3 tint[5];
  tint[0] = vec3(1.00,0.37,0.66); tint[1] = vec3(1.00,0.60,0.35); tint[2] = vec3(0.22,0.84,0.96); tint[3] = vec3(0.24,0.48,1.00); tint[4] = vec3(0.55,0.36,1.00);
  vec2 q = p + 0.16*vec2(sin(p.y*3.1 + t*0.9), sin(p.x*2.7 - t*0.7));
  vec3 sum = vec3(0.80,0.86,1.00)*0.10;
  float all = 0.10;
  for (int i = 0; i < 5; i++) {
    vec2 d = q - spot(float(i), t);
    float w = exp(-dot(d,d)*3.4);
    sum += tint[i]*w; all += w;
  }
  vec3 color = sum/all;
  float env = pow(max(0.0, 1.0 - p.x*p.x), 1.5);
  float y1 = env*0.34*sin(p.x*3.6 + t*2.1);
  float y2 = env*0.24*sin(p.x*4.8 - t*1.6 + 1.3);
  float line = exp(-pow((p.y - y1)/0.05, 2.0)) + 0.6*exp(-pow((p.y - y2)/0.035, 2.0));
  float haze = 0.42*exp(-pow((p.y - y1)/0.22, 2.0)) + 0.25*exp(-pow((p.y - y2)/0.18, 2.0));
  color = mix(color, vec3(1.0), clamp((line*0.9 + haze)*env, 0.0, 0.94));
  float z = sqrt(max(0.0, 1.0 - r*r));
  color = mix(color, vec3(1.0), 0.45*pow(1.0 - z, 3.0));
  color += vec3(0.26)*exp(-length((p - vec2(-0.30,0.58))*vec2(1.0,1.7))*5.0);
  float ball = 1.0 - smoothstep(0.985, 1.01, r);
  vec3 halo = vec3(0.0); float hs = 0.0;
  for (int i = 0; i < 5; i++) {
    vec2 d = normalize(p + 0.0001) - normalize(spot(float(i), t) + 0.0001);
    float w = exp(-dot(d,d)*1.6);
    halo += tint[i]*w; hs += w;
  }
  float glow = 0.62*exp(-max(0.0, r - 0.98)*13.0)*(1.0 - smoothstep(1.12, 1.27, r));
  float alpha = mix(glow, 0.97, ball);
  if (alpha < 0.004) discard;
  gl_FragColor = vec4(mix(halo/hs, clamp(color, 0.0, 1.0), ball), alpha);
}`;

/** size = 그리는 칸(구슬은 그 78%). busy = 생각 중 — 빛이 빨라진다 */
export function AdminAiOrb({ size = 80, busy = false }: { size?: number; busy?: boolean }) {
  const host = useRef<HTMLSpanElement>(null);
  const hurry = useRef(busy);
  hurry.current = busy;
  const [ready, setReady] = useState(false);
  useEffect(() => {
    let disposed = false;
    let cleanup: (() => void) | undefined;
    void import('three').then((THREE) => {
      if (disposed || !host.current) return;
      const renderer = new THREE.WebGLRenderer({ alpha: true, antialias: true, preserveDrawingBuffer: true, powerPreference: 'low-power' });
      renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
      renderer.setSize(size, size);
      renderer.setClearColor(0x000000, 0);
      renderer.domElement.setAttribute('aria-hidden', 'true');
      host.current.appendChild(renderer.domElement);
      const scene = new THREE.Scene();
      const camera = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1);
      const material = new THREE.ShaderMaterial({
        uniforms: { time: { value: 0 } }, transparent: true, depthWrite: false,
        vertexShader: 'varying vec2 vUv; void main(){vUv=uv;gl_Position=vec4(position.xy,0.0,1.0);}',
        fragmentShader: FRAGMENT,
      });
      const geometry = new THREE.PlaneGeometry(2, 2);
      scene.add(new THREE.Mesh(geometry, material));
      const motion = window.matchMedia('(prefers-reduced-motion: reduce)');
      let frame = 0;
      let previous = 0;
      let clock = 0;
      let pace = 1;
      const render = (now: number) => {
        if (disposed || document.hidden) return;
        if (now - previous >= 32 || !previous) {
          // 흐른 시간을 빠르기만큼 쌓는다 — 빨라지고 느려질 때 그림이 튀지 않게
          pace += ((hurry.current ? 3.2 : 1) - pace) * 0.06;
          if (previous && !motion.matches) clock += Math.min(0.1, (now - previous) / 1000) * pace;
          material.uniforms.time.value = clock;
          renderer.render(scene, camera);
          previous = now;
        }
        if (!motion.matches) frame = requestAnimationFrame(render);
      };
      const resume = () => { cancelAnimationFrame(frame); previous = 0; render(performance.now()); };
      document.addEventListener('visibilitychange', resume);
      motion.addEventListener('change', resume);
      render(performance.now());
      setReady(true);
      cleanup = () => {
        cancelAnimationFrame(frame);
        document.removeEventListener('visibilitychange', resume);
        motion.removeEventListener('change', resume);
        geometry.dispose(); material.dispose(); renderer.dispose(); renderer.domElement.remove();
      };
    }).catch(() => { /* The CSS sphere remains available without WebGL. */ });
    return () => { disposed = true; cleanup?.(); };
  }, [size]);
  return <span ref={host} className={`ad3-ai-orb${ready ? ' ready' : ''}`} aria-hidden="true" />;
}
