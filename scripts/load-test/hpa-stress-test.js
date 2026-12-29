import http from 'k6/http';
import { check, group, sleep } from 'k6';

// Uso local:
//   k6 run -e BASE_URL=http://<NLB_DNS> scripts/load-test/hpa-stress-test.js
// Uso via Docker (sem instalar k6):
//   docker run --rm -i -e BASE_URL=http://<NLB_DNS> grafana/k6 run - < scripts/load-test/hpa-stress-test.js

const BASE_URL = (__ENV.BASE_URL || 'http://localhost:8080').replace(/\/$/, '');
const ADMIN_EMAIL = __ENV.ADMIN_EMAIL || 'admin@siaes.com';
const ADMIN_PASSWORD = __ENV.ADMIN_PASSWORD || 'SenhaAdmin1!';

export const options = {
  stages: [
    { duration: '20s', target: 15 },  // Aquecimento inicial
    { duration: '45s', target: 40 },  // Eleva CPU acima do threshold de 70% (request 100m)
    { duration: '60s', target: 60 },  // Pico sustentado para disparar scale-up (1 -> 2 -> 4 pods)
    { duration: '45s', target: 0 },   // Rampa de desaceleração
  ],
  thresholds: {
    http_req_failed: ['rate<0.05'],    // Menos de 5% de erro sob carga intensa
    http_req_duration: ['p(95)<2000'], // p95 abaixo de 2s
  },
};

export function setup() {
  const loginRes = http.post(
    `${BASE_URL}/api/v1/Auth/login`,
    JSON.stringify({ email: ADMIN_EMAIL, password: ADMIN_PASSWORD }),
    { headers: { 'Content-Type': 'application/json' } }
  );

  check(loginRes, {
    'login retorna 200': (r) => r.status === 200,
    'accessToken presente': (r) => {
      try {
        return Boolean(r.json('accessToken'));
      } catch {
        return false;
      }
    },
  });

  if (loginRes.status !== 200) {
    throw new Error(`Falha ao autenticar no setup(): HTTP ${loginRes.status} - ${loginRes.body}`);
  }

  return { token: loginRes.json('accessToken') };
}

export default function (data) {
  const authHeaders = {
    headers: {
      Authorization: `Bearer ${data.token}`,
      'Content-Type': 'application/json',
    },
  };

  group('Leituras operacionais (exercita CPU e descriptografia AES-256)', () => {
    const clientesRes = http.get(`${BASE_URL}/api/v1/Clientes?pageIndex=0&pageSize=20`, authHeaders);
    check(clientesRes, { 'GET /Clientes 200': (r) => r.status === 200 });

    const osRes = http.get(`${BASE_URL}/api/v1/ordens-servico?pageIndex=0&pageSize=20`, authHeaders);
    check(osRes, { 'GET /ordens-servico 200': (r) => r.status === 200 });

    const servicosRes = http.get(`${BASE_URL}/api/v1/Servicos?pageIndex=0&pageSize=20`, authHeaders);
    check(servicosRes, { 'GET /Servicos 200': (r) => r.status === 200 });

    const readyRes = http.get(`${BASE_URL}/health/ready`);
    check(readyRes, { 'GET /health/ready 200': (r) => r.status === 200 });
  });

  sleep(0.2);
}
