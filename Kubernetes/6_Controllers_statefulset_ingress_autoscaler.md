# 6. 컨트롤러 중급: StatefulSet, Ingress, Autoscaler

> **한 줄 요약**: 데이터가 있는 앱은 **StatefulSet**으로 이름과 저장 공간을 지켜 주고, 외부 요청은 **Ingress**로 나눠 보내고, 바쁠 때 늘리는 일은 **Autoscaler**에게 맡긴다.

[3장](3_Controllers_replicaset_deployment_daemonset_job.md)의 Deployment만으로 풀리지 않는 세 가지 문제를 다룹니다. `➕ 보충` 표시는 강의 자료에 없어 덧붙인 내용입니다. 기술 내용은 쿠버네티스 1.38 시점의 공식 문서로 확인했고, 비유와 "설명용 숫자"는 이해를 돕기 위해 만든 것입니다.

## 한눈에 보기

| 순서 | 불편했던 점 | 나온 것 | 핵심 |
|:---:|---|---|---|
| 1 | DB는 Pod마다 역할과 데이터가 다른데, Deployment는 모두 똑같이 다룬다 | StatefulSet | 이름, 저장 공간, 순서를 지킨다 |
| 2 | 서비스마다 외부 주소를 따로 열어야 한다 | Ingress | 주소와 경로를 보고 나눠 보낸다 |
| 3 | 접속자가 늘 때마다 사람이 늘려야 한다 | HPA | Pod **개수**를 조절한다 |
| 4 | Pod를 얼마나 크게 만들지 모르겠다 | VPA | Pod **크기**를 조절한다 |
| 5 | Pod를 늘리려는데 서버에 자리가 없다 | Cluster Autoscaler | **노드** 수를 조절한다 |

> ⚠️ **강의(2019) 이후 크게 바뀐 점**: 강의에서 쓰는 Ingress 컨트롤러 **ingress-nginx는 2026년 3월에 지원이 끝났습니다.** 새로 만든다면 **Gateway API**가 권장됩니다. 자세한 내용은 [2장 끝](#강의-이후-가장-크게-바뀐-것-ingress-nginx-종료와-gateway-api)에 있습니다.

---

## 1. StatefulSet: 이름과 데이터를 지키기

### 두 종류의 앱

**Stateless(상태가 없는) 앱**은 어느 Pod가 받아도 결과가 같습니다. Apache, NGINX, IIS 같은 웹 서버가 대표적입니다. 하나가 죽으면 아무 이름으로나 새로 만들면 됩니다.

![똑같은 웹 서버 여러 대가 요청을 나눠 받는 구조](images/06/01-stateless.png)

**Stateful(상태가 있는) 앱**은 Pod마다 역할이나 데이터가 다릅니다. MongoDB, MariaDB, Redis 같은 데이터 저장소를 여러 대로 묶어 쓸 때가 그렇습니다. 강의는 MongoDB의 구성을 예로 듭니다.

![데이터를 가진 Primary와 Secondary, 투표만 하는 Arbiter](images/06/02-stateful.png)

| 역할 | 하는 일 |
|---|---|
| Primary | 읽기와 쓰기를 모두 받는다 |
| Secondary | Primary의 데이터를 복제해 두고, 읽기를 나눠 맡을 수 있다 |
| Arbiter | DB 데이터는 갖지 않고, Primary가 죽었을 때 새 Primary를 뽑는 **투표에만** 참여한다[^arbiter] |

> **강의와 다르게 그렸습니다.** 강의에는 Arbiter에도 볼륨 3이 붙어 있지만, 데이터를 가진 것처럼 보여서 뺐습니다. Arbiter도 저장 폴더는 필요하지만 **설정 정보만** 담깁니다.[^arbiterdir]

비유하면 Stateless는 **편의점 아르바이트생**(누가 서도 됨), Stateful은 **담당 환자가 정해진 주치의**입니다.

### Deployment로는 무엇이 불편할까

| 필요한 것 | Deployment(ReplicaSet) | StatefulSet |
|---|---|---|
| 정해진 이름 | 무작위 이름. 다시 만들면 바뀐다 | `db-0`, `db-1`처럼 번호. **다시 만들어도 같다** |
| 만들고 지우는 순서 | 순서를 따지지 않는다 | 기본은 하나씩 차례로 |
| Pod마다 다른 저장 공간 | 모든 Pod가 같은 PVC를 가리킨다 | Pod마다 PVC를 자동으로 만든다 |
| Pod 하나를 골라 접속 | Pod 이름이 바뀌어 어렵다 | Headless Service로 이름을 붙인다 |

StatefulSet이 보장하는 것은 **이름, 저장 공간, 순서** 세 가지입니다.[^sts] 하나씩 봅니다.

### ① 이름: 죽어도 같은 이름으로 돌아온다

![다시 만들 때 ReplicaSet은 새 이름, StatefulSet은 같은 이름을 쓰는 비교](images/06/03-pod-names.png)

이름은 `StatefulSet 이름-번호`이고 번호는 기본으로 0부터입니다. **같은 것은 이름이지 IP가 아닙니다.** 새 Pod이므로 IP는 바뀔 수 있습니다.

### ② 순서: 하나씩 차례로

![늘릴 때는 0번부터, 줄일 때는 큰 번호부터 진행하는 순서](images/06/04-ordered-scaling.png)

- **늘릴 때**: 앞 번호가 모두 `Running`이고 `Ready`여야 다음 번호를 만듭니다. Primary가 준비된 뒤 Secondary가 붙어야 하는 구성에 알맞습니다.
- **줄일 때**: 큰 번호부터 지우고, 완전히 끝난 뒤 다음으로 넘어갑니다.
- **버전을 바꿀 때**: 기본값(`RollingUpdate`)은 큰 번호부터 하나씩 지우고 새 버전으로 다시 만듭니다.[^sts]

> ➕ **보충**
> - **readinessProbe가 있어야 순서가 의미 있습니다.** 이 검사가 없으면 컨테이너가 시작되자마자 Ready로 보기 때문에, DB가 준비되기 전에 다음 Pod가 뜰 수 있습니다.[^probe] ([4장](4_Pod_lifecycle_probe_qos_scheduling.md))
> - 순서가 필요 없으면 `podManagementPolicy: Parallel`로 한꺼번에 만들고 지울 수 있습니다. 이름과 저장 공간은 그대로 지켜집니다.[^sts]
> - 순서대로 종료하려면 **먼저 `replicas: 0`으로 줄인 뒤** 지우세요. StatefulSet을 바로 삭제하면 종료 순서를 보장하지 않습니다.[^sts]

### ③ 저장 공간: Pod마다 자기 볼륨

PVC(저장 공간 신청서)를 직접 만드는 대신 `volumeClaimTemplates`에 양식을 적어 두면, Pod마다 하나씩 만들어집니다. PV와 동적 프로비저닝은 [5장](5_Objects_headless_service_storage_auth_dashboard.md)에서 다룹니다.

![Pod마다 PVC와 PV가 하나씩 연결되고 다시 만들어진 Pod가 기존 PVC에 붙는 구조](images/06/05-volume-claim.png)

PVC 이름은 `양식 이름-StatefulSet 이름-번호`입니다. 양식이 `data`, StatefulSet이 `db`면 `data-db-2`가 됩니다.[^pvcname] 새 `db-2`도 이름이 같으니 같은 PVC를 찾아 **이전 데이터를 그대로** 씁니다.

**Pod를 줄이거나 StatefulSet을 지워도 PVC는 기본으로 지워지지 않습니다.** 데이터를 지키기 위해서입니다.[^sts] 대신 안 쓰는 볼륨의 비용이 계속 나갈 수 있습니다.

> ➕ **보충**: 1.32부터 정식 기능이 된 `persistentVolumeClaimRetentionPolicy`로 바꿀 수 있습니다.[^pvcgate] `whenScaled: Delete`면 줄일 때, `whenDeleted: Delete`면 StatefulSet을 지울 때 PVC도 지웁니다. 노드 장애로 Pod가 다시 만들어질 때는 이 설정과 상관없이 PVC가 남습니다.[^sts]

### ④ 접속: Headless Service로 Pod 하나를 부르기

쓰기는 Primary에만 보내야 합니다. 그런데 일반 Service는 여러 Pod 중 하나로 나눠 보내므로 고를 수 없습니다. 그래서 IP가 없는 **Headless Service**를 만들고, StatefulSet의 `serviceName`에 그 이름을 적습니다.

![Headless Service의 이름으로 Primary Pod의 IP를 찾아 접속하는 순서](images/06/06-headless-dns.png)

| 부르는 이름 | 돌아오는 것 |
|---|---|
| `db-0.db-headless` | `db-0`의 IP (같은 Namespace에서) |
| `db-0.db-headless.default.svc.cluster.local` | 같은 것의 전체 이름 |
| `db-headless` | 준비된 모든 Pod의 IP 목록[^dns] |

### StatefulSet YAML

```yaml
apiVersion: v1
kind: Service
metadata:
  name: db-headless
spec:
  clusterIP: None              # ★ Headless Service
  selector:
    app: db
  ports:
  - port: 6379
---
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: db
spec:
  serviceName: db-headless     # ★ 위 Service와 연결
  replicas: 3
  selector:
    matchLabels:
      app: db
  template:
    metadata:
      labels:
        app: db
    spec:
      containers:
      - name: redis
        image: redis:8.4
        ports:
        - containerPort: 6379
        readinessProbe:        # 이 검사를 통과해야 다음 Pod로 넘어간다
          exec:
            command: ["redis-cli", "ping"]
        volumeMounts:
        - name: data           # 아래 양식 이름과 같아야 한다
          mountPath: /data
  volumeClaimTemplates:        # ★ Pod마다 PVC를 하나씩 만든다
  - metadata:
      name: data
    spec:
      accessModes: ["ReadWriteOnce"]
      resources:
        requests:
          storage: 1Gi         # storageClassName을 생략하면 기본 StorageClass를 쓴다
```

> ➕ **보충: StatefulSet은 DB 복제를 대신해 주지 않습니다.** 위 YAML은 서로 모르는 Redis 3개를 띄울 뿐입니다. 누가 Primary인지 정하고 데이터를 복제하는 설정은 따로 해야 합니다. 공식 MySQL 예제도 "0번이면 Primary"라는 스크립트를 직접 넣습니다.[^mysql] 실무에서는 이 일을 자동화한 **오퍼레이터**나 클라우드의 관리형 DB도 많이 씁니다.

## 2. Ingress: 외부 요청을 나눠 보내기

### 왜 필요할까

쇼핑몰이 쇼핑, 고객센터, 주문 서비스로 나뉘어 있습니다. 각각 LoadBalancer나 NodePort로 열면 **주소와 포트가 서비스마다 달라집니다.** 사용자는 `www.mall.com` 하나로 들어오고 싶어 합니다.

![경로에 따라 서로 다른 서비스로 요청을 나누는 구조](images/06/07-ingress-path.png)

**Ingress**는 도메인과 경로를 보고 HTTP와 HTTPS 요청을 알맞은 Service로 보내는 규칙입니다. 건물 입구의 **안내 데스크**와 비슷합니다. DB 접속 같은 다른 프로토콜은 Ingress가 다루지 않으므로 NodePort나 LoadBalancer를 씁니다.[^ing]

### Ingress는 규칙일 뿐, 일은 컨트롤러가 한다

![Ingress 규칙을 컨트롤러가 읽고 요청을 전달하는 구조](images/06/08-ingress-controller.png)

- **Ingress**: "이 주소는 저 Service로"라고 적은 문서
- **Ingress Controller**: 규칙을 읽고 실제로 요청을 전달하는 프로그램 (Kong, Traefik 등)

**컨트롤러가 없으면 Ingress를 만들어도 아무 일도 일어나지 않습니다.**[^ing] 컨트롤러는 직접 골라 설치합니다. 컨트롤러도 Pod이므로, 외부 요청을 받을 Service가 그 앞에 필요합니다.

> ➕ **보충: 요청이 앱의 Service IP를 꼭 거치지는 않습니다.** 예를 들어 ingress-nginx는 기본으로 Service에 속한 **Pod의 IP로 바로** 보냅니다. 세션 고정 같은 기능을 쓰고 부담을 줄이기 위해서입니다.[^nginxep] 이때 Service는 "어떤 Pod로 보낼지" 알려 주는 명단입니다. 컨트롤러마다 다를 수 있습니다.

### 쓰임 ①: 도메인과 경로로 나누기

강의의 쇼핑몰 규칙을 지금 문법으로 쓴 것입니다.

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: mall
spec:
  ingressClassName: my-class     # 설치한 컨트롤러의 클래스 (kubectl get ingressclass)
  tls:
  - hosts: ["www.mall.com"]
    secretName: secret-https     # 인증서가 든 Secret (쓰임 ③)
  rules:
  - host: www.mall.com
    http:
      paths:
      - path: /
        pathType: Prefix         # ★ 꼭 적어야 한다
        backend:
          service:
            name: svc-shopping
            port:
              number: 8080
      - path: /customer
        pathType: Prefix
        backend:
          service:
            name: svc-customer
            port:
              number: 8080
      - path: /order
        pathType: Prefix
        backend:
          service:
            name: svc-order
            port:
              number: 8080
```

`/order`는 `/`에도 맞지만, **가장 길게 맞는 경로가 우선**이므로 `svc-order`로 갑니다.[^ing]

| `pathType` | 맞는 기준 | `/order`로 적었을 때 |
|---|---|---|
| `Prefix` | `/`로 나눈 단위로 앞부분이 같다 | `/order`, `/order/1`은 맞고 `/orders`는 아니다 |
| `Exact` | 완전히 같다 | `/order`만 맞고 `/order/`는 아니다 |
| `ImplementationSpecific` | 컨트롤러가 정한다 | 컨트롤러 문서를 확인한다 |

> **강의와 문법이 다릅니다.** 강의의 `serviceName`은 옛 API(`v1beta1`)의 필드입니다. 1.22부터 이 API를 쓸 수 없고, 지금은 `service.name`과 `service.port`로 적습니다.[^deprecation]

### 쓰임 ②: Canary로 일부만 새 버전에 보내기

[1장](1_Kubernetes_basics_container_pod_service.md)의 Canary는 Pod 개수로 비율을 맞췄습니다. 10%를 보내려면 Pod가 10개쯤 필요합니다. 입구에서 나누면 **Pod 수와 상관없이** 비율을 정할 수 있고, 특정 사용자만 골라 보낼 수도 있습니다.

![헤더가 있으면 새 버전으로, 없으면 9대 1로 나누는 흐름](images/06/09-canary.png)

이 기능은 Ingress 표준이 아니어서 컨트롤러마다 설정이 다릅니다. 새로 만든다면 표준에 들어 있는 Gateway API로 쓰는 편이 좋습니다.

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: app
spec:
  parentRefs:
  - name: my-gateway           # 미리 만들어 둔 Gateway
  hostnames: ["www.app.com"]
  rules:
  - matches:
    - headers:
      - name: Language         # 이 헤더가 있으면 모두 새 버전으로
        value: kr
    backendRefs:
    - name: svc-v2
      port: 8080
  - backendRefs:               # 나머지는 90 대 10
    - name: svc-v1
      port: 8080
      weight: 90
    - name: svc-v2
      port: 8080
      weight: 10
```

`weight`는 퍼센트가 아니라 **전체 합에서 차지하는 비율**입니다. 9와 1로 적어도 같습니다.[^split]

<details>
<summary>강의 방식: ingress-nginx의 annotation 펼쳐 보기</summary>

같은 `host`로 Ingress를 하나 더 만들고 annotation을 붙입니다. **ingress-nginx에서만** 통하는 설정이며, 이미 쓰고 있는 곳을 이해하기 위한 내용입니다.

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: canary-v2
  annotations:
    nginx.ingress.kubernetes.io/canary: "true"
    nginx.ingress.kubernetes.io/canary-by-header: "Language"
    nginx.ingress.kubernetes.io/canary-by-header-value: "kr"
    nginx.ingress.kubernetes.io/canary-weight: "10"
spec:
  ingressClassName: nginx
  rules:
  - host: www.app.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: svc-v2
            port:
              number: 8080
```

우선순위는 헤더 → 쿠키 → 비율입니다. 비율은 요청마다 무작위로 정하므로 정확히 10%가 되지는 않습니다.[^nginxcanary]

</details>

### 쓰임 ③: HTTPS를 입구에서 처리하기

앱마다 인증서를 넣는 대신, 컨트롤러가 한곳에서 암호를 풉니다. 이를 **TLS 종료(termination)** 라고 합니다.

![컨트롤러가 Secret의 인증서로 HTTPS를 풀고 앱에는 HTTP로 전달하는 구조](images/06/10-tls.png)

```bash
kubectl create secret tls secret-https --cert=tls.crt --key=tls.key
```

그다음 Ingress의 `tls.secretName`에 이 이름을 적습니다. 위 `mall` 예제에 이미 들어 있습니다.

- Secret의 키 이름은 반드시 **`tls.crt`와 `tls.key`** 입니다. 강의의 다른 그림에 나온 `ca.crt`, `ca.key`로는 안 됩니다.
- `tls.hosts`는 `rules.host`와 같아야 합니다.
- 기본 모델에서 컨트롤러와 앱 사이는 **암호화되지 않은 HTTP**입니다.[^ing]

### 컨트롤러가 여러 개라면: IngressClass

한 클러스터에 컨트롤러를 둘 이상 둘 수 있습니다. 어느 쪽이 맡을지는 `ingressClassName`으로 정합니다.

![Ingress가 IngressClass를 통해 맡을 컨트롤러를 고르는 구조](images/06/11-ingress-class.png)

강의에서는 class를 비워 둔 Ingress를 **nginx와 Kong이 둘 다** 처리합니다. 지금은 이렇게 동작한다고 기대하면 안 됩니다. 기본 IngressClass가 하나 정해져 있으면 비워 둔 새 Ingress에 그 클래스가 채워집니다.[^ing] 기본 클래스가 없을 때의 동작은 컨트롤러마다 다르고, ingress-nginx는 기본으로 무시합니다.[^nginxcli] **항상 직접 적는 것이 안전합니다.**

### 강의 이후 가장 크게 바뀐 것: ingress-nginx 종료와 Gateway API

| 이름 | 지금 상태 |
|---|---|
| **ingress-nginx** (쿠버네티스 커뮤니티, 강의에서 사용) | **2026년 3월 종료.** 저장소가 보관 처리됐고, 이후 발견되는 보안 취약점도 고치지 않는다[^retire] |
| NGINX Ingress Controller (NGINX를 만드는 곳) | 이름만 비슷한 **다른 제품**. 계속 개발 중이다[^f5] |
| **Ingress API** | 계속 쓸 수 있고 없앨 계획도 없다. 다만 새 기능은 더 추가되지 않는다[^ing] |
| **Gateway API** | Ingress의 후속. 쿠버네티스 프로젝트가 권장한다[^gw] |

이미 설치한 ingress-nginx가 갑자기 멈추지는 않습니다. 하지만 외부 요청을 직접 받는 프로그램이 보안 수정을 받지 못하므로 **옮겨야 합니다.**[^retire]

> ➕ **보충: Gateway API는 역할을 나눴습니다.**
>
> | 만드는 것 | 뜻 | 주로 맡는 사람 |
> |---|---|---|
> | GatewayClass | 어떤 컨트롤러를 쓸지 | 인프라 제공자 |
> | Gateway | 어떤 포트와 도메인을 열지 | 클러스터 운영자 |
> | HTTPRoute | 어떤 요청을 어느 Service로 보낼지 | 앱 개발자 |
>
> Ingress처럼 **구현체를 따로 설치**해야 하고, 기존 Ingress는 Gateway API 형식으로 바꿔 줘야 합니다.[^gw]

## 3. Autoscaler: 바쁠 때 알아서 늘리기

늘릴 수 있는 것은 세 가지입니다.

| | HPA | VPA | CA (Cluster Autoscaler) |
|---|---|---|---|
| 조절하는 것 | Pod **개수** | Pod **크기**(CPU, 메모리 요청량) | **노드** 수 |
| 식당에 비유하면 | 직원을 더 뽑는다 | 일 잘하는 직원으로 바꾼다 | 매장을 넓힌다 |
| 늘리기 / 줄이기 | Scale Out / In | Scale Up / Down | 노드 추가 / 삭제 |
| 알맞은 곳 | 빨리 뜨는 Stateless 앱 | 개수를 늘리기 어려운 앱 | 클라우드처럼 노드를 자동으로 만들 수 있는 곳 |
| 설치 | 기본 내장. Metrics Server는 따로 | 따로 설치 | 따로 설치하거나 클라우드가 제공 |

> 강의의 구조 그림에는 HPA, VPA, CA가 모두 Controller Manager 안에 있습니다. 실제로 **안에 있는 것은 HPA뿐**입니다.[^kcm] VPA와 CA는 별도로 돌아가는 프로그램입니다.[^vpa][^node]

### HPA: Pod 개수를 조절

![HPA가 Deployment의 replicas를 바꿔 Pod를 늘리는 구조](images/06/12-hpa.png)

HPA는 Pod를 직접 만들지 않습니다. **Deployment의 `replicas` 숫자만 바꾸고**, 나머지는 Deployment가 합니다. 강의 그림에는 ReplicaSet을 바꾸는 것으로 나오지만, Deployment를 쓴다면 HPA도 Deployment에 연결합니다.[^hpa] StatefulSet에도 쓸 수 있고, 노드마다 하나씩 띄우는 DaemonSet에는 쓸 수 없습니다.

### VPA: Pod 크기를 조절

![VPA가 Pod의 CPU와 메모리 요청량을 늘리는 구조](images/06/13-vpa.png)

사용 기록을 분석해 알맞은 요청량을 추천하고 적용합니다. 강의에서는 바꿀 때 **항상 재시작**하지만, 지금은 고를 수 있습니다.

| `updateMode` | 하는 일 |
|---|---|
| `Off` | 추천만 하고 바꾸지 않는다. **처음 써 볼 때 안전하다** |
| `Initial` | Pod를 새로 만들 때만 적용한다 |
| `Recreate` | Pod를 내보내고 새 크기로 다시 만든다 (강의 방식) |
| `InPlaceOrRecreate` | 실행 중에 바꿔 보고, 안 되면 다시 만든다 |

`InPlaceOrRecreate`는 VPA 1.6에서 정식 기능이 됐고[^vpafeat], 바탕이 되는 "실행 중 크기 변경"은 쿠버네티스 1.35에서 정식 기능이 됐습니다.[^resize] 예전의 `Auto`는 사용 중단됐습니다.[^vpa]

**HPA와 함께 쓸 수 있을까?** 강의는 안 된다고 하지만, 정확히는 **같은 지표(CPU나 메모리)를 함께 쓰면 안 됩니다.** HPA는 CPU, VPA는 메모리처럼 나누는 것은 가능합니다.[^vpalimit] CPU를 함께 쓰면 VPA가 요청량을 바꿀 때마다 HPA가 보는 사용률까지 달라져 서로 방해합니다.

### CA: 노드 수를 조절

![자리가 없는 Pod가 생기면 노드를 추가하고 한가해지면 지우는 순서](images/06/14-cluster-autoscaler.png)

강의 그림은 스케줄러가 CA를 부르는 것처럼 보입니다. 실제로는 **CA가 "자리가 없어 대기 중인 Pod"를 직접 찾아** 클라우드에 노드를 요청합니다.[^ca]

- **실제 사용량이 아니라 `requests`(요청량)를 봅니다.** 노드의 CPU가 90%여도 대기 중인 Pod가 없으면 늘리지 않습니다.[^node]
- 노드를 줄일 때는 기본으로 요청량이 50%보다 적고, 그 Pod들을 다른 노드로 옮길 수 있는 상태가 10분 넘게 이어져야 합니다.[^ca]

> ➕ **보충**: **Karpenter**도 쿠버네티스 SIG가 함께 후원하는 노드 오토스케일러입니다. CA는 미리 정한 노드 그룹의 수를 조절하고, Karpenter는 조건에 맞는 노드를 그때그때 골라 만듭니다.[^node]

**HPA와 CA는 함께 씁니다.** 접속자 증가 → HPA가 Pod 추가 → 자리 부족 → CA가 노드 추가로 이어집니다. 노드가 뜨는 데는 시간이 걸리므로 갑자기 몰리는 접속까지 바로 막아 주지는 못합니다.

## 4. HPA 자세히 보기

### 사용량은 어떻게 전달될까

![cAdvisor에서 Metrics Server와 API 서버를 거쳐 HPA로 사용량이 전달되는 경로](images/06/15-metrics-pipeline.png)

1. 노드의 **kubelet**에 들어 있는 **cAdvisor**가 컨테이너의 사용량을 잽니다.
2. **Metrics Server**가 모든 노드의 kubelet에서 값을 모읍니다.
3. **HPA 컨트롤러**가 기본 **15초마다** API 서버를 통해 값을 읽습니다. `kubectl top`도 같은 값을 봅니다.[^pipeline]

Metrics Server가 없으면 CPU, 메모리 기준의 HPA는 동작하지 않습니다. 요청 수처럼 다른 값을 쓰려면 Prometheus 같은 모니터링 도구와, 그 값을 쿠버네티스 API로 바꿔 주는 **어댑터**가 함께 필요합니다.[^adapter]

### 몇 개로 늘릴지 계산하기

```text
필요한 Pod 수 = 올림( 현재 Pod 수 × 현재 평균 ÷ 목표 )
```

강의의 예입니다. Pod의 CPU `requests`가 200m(0.2코어)이고 목표가 50%면, **목표는 Pod마다 100m**입니다. `limits`(500m)가 아니라 `requests`가 기준입니다.

![부하에 따라 Pod가 2개에서 6개, 3개, 2개로 바뀌는 과정](images/06/16-hpa-timeline.png)

2개가 300m씩 쓰면 모두 600m입니다. 6개로 나누면 100m씩이니 목표와 맞습니다.

| 규칙 | 기본값[^hpa] |
|---|---|
| 늘릴 때 | 기다리지 않는다. 15초마다 4개 또는 현재의 100% 중 **많은 쪽**까지 늘린다 |
| 줄일 때 | 최근 **5분** 동안 계산한 값 중 **가장 큰 값**까지만 줄인다 |
| 조금 다를 때 | 목표와 10% 이내로 차이 나면 그대로 둔다 |
| 지표가 여러 개일 때 | 각각 계산해 **가장 큰 값**을 쓴다 |

줄일 때 5분을 보는 이유는 부하가 잠깐 줄었다가 다시 늘 때 Pod를 지웠다 만들기를 반복하지 않기 위해서입니다.

### 무엇을 기준으로 삼을까

| `type` | 보는 것 | 목표 적는 법 | 필요한 것 |
|---|---|---|---|
| `Resource` | Pod의 CPU, 메모리 | `Utilization`(요청량의 %) 또는 `AverageValue`(예: `100m`) | Metrics Server |
| `Pods` | Pod마다 나오는 다른 값 (예: 초당 패킷 수) | `AverageValue` | 어댑터 |
| `Object` | 다른 오브젝트의 값 (예: Ingress의 초당 요청 수) | `Value` 또는 `AverageValue` | 어댑터 |
| `External` | 클러스터 밖의 값 (예: 메시지 큐 길이) | `Value` 또는 `AverageValue` | 어댑터 |

강의 그림은 `Resource` 옆에 `Value`도 그려 놓았지만, CPU와 메모리에는 쓸 수 없습니다. `Utilization`이나 `AverageValue`를 적어야 합니다.[^hpaval]

### HPA YAML

```yaml
apiVersion: autoscaling/v2       # v2beta2는 1.26부터 쓸 수 없다
kind: HorizontalPodAutoscaler
metadata:
  name: stateless-app1
spec:
  scaleTargetRef:                # ★ 조절할 대상
    apiVersion: apps/v1
    kind: Deployment
    name: stateless-app1
  minReplicas: 2
  maxReplicas: 10
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 50   # requests의 50%를 유지
  behavior:                      # 생략하면 기본값을 쓴다
    scaleDown:
      stabilizationWindowSeconds: 300
```

> ➕ **보충**
> - HPA를 쓰면 **Deployment YAML에서 `replicas`를 빼세요.** 남겨 두면 `kubectl apply`를 할 때마다 그 숫자로 되돌아갑니다. 이미 운영 중이라면 그냥 지울 때 **잠시 1개로 줄 수 있으니** 공식 문서의 순서를 따르세요.[^hpa]
> - 1.37부터 `minReplicas: 0`이 기본으로 허용됩니다(베타). `Object`나 `External` 지표가 하나 이상 있어야 합니다.[^zero]

## 5. 헷갈리기 쉬운 점

| 헷갈리는 말 | 정확히는 |
|---|---|
| StatefulSet은 IP가 고정된다 | 고정되는 것은 이름과 저장 공간이다. IP는 바뀔 수 있다 |
| StatefulSet이면 DB가 알아서 복제된다 | 복제는 DB 설정이나 오퍼레이터가 한다 |
| Ingress를 만들면 외부에서 접속된다 | 컨트롤러와 그 앞의 Service가 있어야 한다 |
| ingress-nginx가 끝났으니 Ingress도 없어진다 | 컨트롤러 하나가 끝난 것이다. Ingress API는 남아 있다 |
| HPA의 50%는 노드 CPU의 50%다 | Pod의 `requests`에 대한 50%다 |
| CA는 노드 CPU가 높으면 늘린다 | 자리가 없어 대기 중인 Pod가 있을 때 늘린다 |

## 6. 실무에서 자주 겪는 문제

### StatefulSet

| 증상 | 원인 | 확인과 조치 |
|---|---|---|
| `db-1`이 만들어지지 않는다 | `db-0`이 Ready가 아니다 | `kubectl describe pod db-0`, `kubectl logs db-0` |
| Pod가 계속 `Pending`이다 | PVC에 연결할 볼륨이 없다 | `kubectl get pvc`, `kubectl describe pvc data-db-0` |
| 잘못된 버전을 되돌렸는데 그대로다 | 고장 난 Pod가 Ready가 되기를 계속 기다린다 | 설정을 되돌린 뒤 **고장 난 Pod를 직접 지운다**[^sts] |
| 노드가 죽었는데 Pod가 `Terminating`에서 멈췄다 | 옛 Pod가 정말 끝났는지 알 수 없어 새로 만들지 않는다 | 아래 설명 |

**노드가 죽으면 StatefulSet은 저절로 복구되지 않을 수 있습니다.** 같은 이름의 Pod가 둘이면 데이터가 망가질 수 있어서, 옛 Pod가 끝난 것이 확인될 때까지 기다립니다. 노드가 꺼진 것을 **직접 확인한 뒤** 노드 오브젝트를 지우거나[^force], `node.kubernetes.io/out-of-service` taint(노드에 붙이는 표시)를 붙입니다.[^shutdown] 노드가 살아 있을 수도 있는데 `--force`로 Pod를 지우는 것은 위험합니다.

### Ingress

사용자에게서 먼 쪽, 즉 앱부터 확인합니다.

| 순서 | 확인할 것 | 명령 |
|:---:|---|---|
| 1 | 앱의 Service에 Pod가 연결됐나 | `kubectl get endpointslices -l kubernetes.io/service-name=svc-order` |
| 2 | 규칙과 클래스가 맞나 | `kubectl describe ingress mall` |
| 3 | 그 클래스가 실제로 있나 | `kubectl get ingressclass` |
| 4 | 컨트롤러가 떠 있고 오류가 없나 | `kubectl get pods -A`, 컨트롤러 Pod의 `kubectl logs` |
| 5 | 도메인을 빼고 시험하면 되나 | `curl -H "Host: www.mall.com" http://<컨트롤러 주소>/order` |

**404가 나온다면** 두 곳을 의심합니다. 맞는 규칙이 없어 **컨트롤러**가 답했거나, 요청은 잘 갔지만 **앱**에 그 경로가 없는 경우입니다. 규칙이 `/order`여도 경로는 보통 그대로 전달됩니다. 앱이 `/`만 안다면 경로를 바꿔 주는 설정(rewrite)이 필요합니다.[^nginxcanary]

### HPA

| 증상 | 원인 | 확인과 조치 |
|---|---|---|
| `TARGETS`가 `<unknown>`이다 | Metrics Server가 없거나 `requests`가 없다 | `kubectl top pods`, `kubectl describe hpa` |
| 늘어난 Pod가 `Pending`이다 | 노드에 자리가 없다 | CA를 쓰거나 노드를 늘린다 |
| 목표를 넘었는데 덜 늘어난다 | 준비 안 된 Pod는 사용량을 0으로 보고 계산한다[^hpa] | Pod가 빨리 Ready가 되게 한다 |
| 더 늘지 않는다 | `maxReplicas`에 닿았다 | `kubectl get hpa`에서 `MAXPODS`와 `REPLICAS` 비교 |

`requests`가 없으면 사용률(`Utilization`)을 계산할 수 없어 그 지표로는 아무 일도 하지 않습니다.[^hpa] 이때도 `AverageValue`처럼 직접 값을 적는 방식은 쓸 수 있습니다.

---

## 완성된 그림

![Ingress, Deployment, StatefulSet과 오토스케일러를 합친 전체 구조](images/06/17-overview.png)

실선은 **요청과 데이터가 가는 길**, 점선은 **규모를 조절하는 길**입니다.

## 복습 질문

먼저 답해 보고 펼쳐 보세요.

<details>
<summary>1. db-1 Pod가 삭제되고 다른 노드에서 다시 만들어졌다. 어떻게 이전 데이터를 그대로 쓸까?</summary>

이름이 같기 때문입니다. 새 Pod도 `db-1`이므로 `data-db-1` PVC를 그대로 씁니다. PVC는 Pod가 지워져도 남아 있습니다. 단, 볼륨이 그 노드에서도 연결할 수 있는 종류여야 합니다. 노드 디스크를 쓰는 로컬 볼륨이라면 다른 노드로 옮겨 갈 수 없습니다.
</details>

<details>
<summary>2. StatefulSet을 3개에서 1개로 줄였다. 어떤 Pod가 남고, 볼륨은 어떻게 될까?</summary>

`db-2`, `db-1` 순서로 종료되고 `db-0`이 남습니다. PVC 3개는 기본 설정에서 모두 남습니다. 다시 3개로 늘리면 예전 데이터가 그대로 붙으므로, 오래된 데이터를 써도 괜찮은지 확인해야 합니다.
</details>

<details>
<summary>3. Ingress를 만들었는데 외부에서 접속되지 않는다. 가장 먼저 의심할 것은?</summary>

Ingress Controller가 설치돼 있는지입니다. Ingress는 규칙일 뿐이라 컨트롤러가 없으면 아무 효과가 없습니다. 컨트롤러가 있다면 `ingressClassName`이 맞는지, 컨트롤러 앞의 Service에 외부 주소가 있는지 봅니다.
</details>

<details>
<summary>4. CPU requests가 500m인 Pod 4개가 평균 400m를 쓰고 있다. HPA 목표가 50%면 몇 개가 될까?</summary>

목표는 500m의 50%인 250m입니다. 4 × 400 ÷ 250 = 6.4이고, 올림해서 **7개**입니다. `maxReplicas`가 7 이상일 때의 답입니다.
</details>

<details>
<summary>5. HPA로 Pod를 10개까지 늘리게 했는데, 접속이 몰리자 3개가 Pending이다. HPA를 고쳐야 할까?</summary>

HPA는 제 일을 했습니다. 노드에 `requests`만큼의 자리가 없는 것이므로 노드를 늘려야 합니다. Cluster Autoscaler나 Karpenter가 있으면 대기 중인 Pod를 보고 노드를 추가합니다. `requests`가 필요 이상으로 크지 않은지도 확인합니다.
</details>

## 참고 자료

강의 자료 「[중급편] 컨트롤러」(김태민, 인프런)를 바탕으로 했고, 아래 문서로 내용을 확인했습니다. (확인일: 2026-12-28)

[^arbiter]: [MongoDB – Replica Set Arbiter](https://www.mongodb.com/docs/manual/core/replica-set-arbiter/)
[^arbiterdir]: [MongoDB – Add an Arbiter to a Self-Managed Replica Set](https://www.mongodb.com/docs/manual/tutorial/add-replica-set-arbiter/)
[^sts]: [Kubernetes – StatefulSets](https://kubernetes.io/docs/concepts/workloads/controllers/statefulset/)
[^probe]: [Kubernetes – Pod Lifecycle: Container probes](https://kubernetes.io/docs/concepts/workloads/pods/pod-lifecycle/#container-probes)
[^pvcname]: [Kubernetes 소스 – getPersistentVolumeClaimName](https://github.com/kubernetes/kubernetes/blob/master/pkg/controller/statefulset/stateful_set_utils.go), [StatefulSet Basics 실습](https://kubernetes.io/docs/tutorials/stateful-application/basic-stateful-set/)
[^pvcgate]: [Kubernetes – Feature Gates (`StatefulSetAutoDeletePVC`)](https://kubernetes.io/docs/reference/command-line-tools-reference/feature-gates/)
[^dns]: [Kubernetes – DNS for Services and Pods](https://kubernetes.io/docs/concepts/services-networking/dns-pod-service/)
[^mysql]: [Kubernetes – Run a Replicated Stateful Application](https://kubernetes.io/docs/tasks/run-application/run-replicated-stateful-application/)
[^ing]: [Kubernetes – Ingress](https://kubernetes.io/docs/concepts/services-networking/ingress/)
[^nginxep]: [Ingress-NGINX – Miscellaneous: Why endpoints and not services](https://github.com/kubernetes/ingress-nginx/blob/main/docs/user-guide/miscellaneous.md)
[^deprecation]: [Kubernetes – Deprecated API Migration Guide](https://kubernetes.io/docs/reference/using-api/deprecation-guide/)
[^split]: [Gateway API – HTTP traffic splitting](https://gateway-api.sigs.k8s.io/guides/user-guides/traffic-splitting/)
[^nginxcanary]: [Ingress-NGINX – Annotations (Canary, Rewrite)](https://github.com/kubernetes/ingress-nginx/blob/main/docs/user-guide/nginx-configuration/annotations.md)
[^nginxcli]: [Ingress-NGINX – Command line arguments (`--watch-ingress-without-class`)](https://github.com/kubernetes/ingress-nginx/blob/main/docs/user-guide/cli-arguments.md)
[^retire]: [Kubernetes Blog – Ingress NGINX Retirement: What You Need to Know](https://kubernetes.io/blog/2025/11/11/ingress-nginx-retirement/), [GitHub – kubernetes/ingress-nginx (보관됨)](https://github.com/kubernetes/ingress-nginx)
[^f5]: [GitHub – nginx/kubernetes-ingress](https://github.com/nginx/kubernetes-ingress)
[^gw]: [Kubernetes – Gateway API](https://kubernetes.io/docs/concepts/services-networking/gateway/)
[^kcm]: [Kubernetes – kube-controller-manager (`--controllers`)](https://kubernetes.io/docs/reference/command-line-tools-reference/kube-controller-manager/)
[^vpa]: [Kubernetes – Vertical Pod Autoscaling](https://kubernetes.io/docs/concepts/workloads/autoscaling/vertical-pod-autoscale/)
[^vpafeat]: [VPA – Features: In-Place Updates](https://github.com/kubernetes/autoscaler/blob/master/vertical-pod-autoscaler/docs/features.md)
[^vpalimit]: [VPA – Known limitations](https://github.com/kubernetes/autoscaler/blob/master/vertical-pod-autoscaler/docs/known-limitations.md)
[^resize]: [Kubernetes Blog – v1.35: In-Place Pod Resize Graduates to Stable](https://kubernetes.io/blog/2025/12/19/kubernetes-v1-35-in-place-pod-resize-ga/)
[^node]: [Kubernetes – Node Autoscaling](https://kubernetes.io/docs/concepts/cluster-administration/node-autoscaling/)
[^ca]: [Cluster Autoscaler – FAQ](https://github.com/kubernetes-sigs/cluster-autoscaler/blob/main/pkg/FAQ.md)
[^hpa]: [Kubernetes – Horizontal Pod Autoscaling](https://kubernetes.io/docs/concepts/workloads/autoscaling/horizontal-pod-autoscale/)
[^pipeline]: [Kubernetes – Resource metrics pipeline](https://kubernetes.io/docs/tasks/debug/debug-cluster/resource-metrics-pipeline/)
[^adapter]: [GitHub – Prometheus Adapter](https://github.com/kubernetes-sigs/prometheus-adapter)
[^hpaval]: [Kubernetes 소스 – HPA 검증 코드 (validateResourceSource)](https://github.com/kubernetes/kubernetes/blob/master/pkg/apis/autoscaling/validation/validation.go)
[^zero]: [Kubernetes – Horizontal Pod Autoscaling: Scaling to and from zero](https://kubernetes.io/docs/concepts/workloads/autoscaling/horizontal-pod-autoscale/#scaling-to-and-from-zero)
[^force]: [Kubernetes – Force Delete StatefulSet Pods](https://kubernetes.io/docs/tasks/run-application/force-delete-stateful-set-pod/)
[^shutdown]: [Kubernetes – Node Shutdowns: Non-graceful node shutdown](https://kubernetes.io/docs/concepts/cluster-administration/node-shutdown/#non-graceful-node-shutdown)
