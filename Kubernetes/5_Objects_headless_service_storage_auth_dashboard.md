# 5. 오브젝트 심화: 이름으로 찾기, 저장 공간 자동 생성, 접근 권한 (Objects)

> **한 줄 요약**: Pod와 디스크는 수시로 생기고 사라진다. 그래서 **IP 대신 이름으로 찾고, 디스크는 주문하면 만들어지게 하고, 누가 무엇을 할 수 있는지는 권한으로 정해 둔다.**

[2장](2_Objects_pod_service_volume_configmap_namespace.md)에서 배운 Service와 Volume을 한 단계 더 들어가고, 클러스터에 접근하는 사람과 Pod를 가려내는 방법을 배웁니다. `➕ 보충` 표시는 강의 자료에 없어 덧붙인 내용입니다. 기술 내용은 공식 문서로 확인했고, 비유와 예시 IP·이름은 이해를 돕기 위해 만든 것입니다.

## 한눈에 보기

| 순서 | 불편했던 점 | 나온 것 | 핵심 |
|:---:|---|---|---|
| 1 | 상대의 IP를 미리 알 수 없다 | 클러스터 DNS | Service 이름으로 IP를 찾는다 |
| 2 | 특정 Pod 하나에 바로 붙고 싶다 | Headless Service | 대표 IP 없이 Pod IP를 알려 준다 |
| 3 | 클러스터 밖 서버도 Service처럼 쓰고 싶다 | EndpointSlice, ExternalName | 바깥 IP나 도메인을 Service 뒤에 숨긴다 |
| 4 | 디스크와 PV를 하나씩 손으로 만든다 | StorageClass | PVC를 만들면 PV가 자동으로 생긴다 |
| 5 | 아무나 클러스터를 조작하면 안 된다 | 인증, 인가(RBAC) | 누구인지 확인하고, 허용한 일만 시킨다 |
| 6 | 명령어 대신 화면으로 보고 싶다 | Dashboard → Headlamp | 편한 만큼 권한을 좁게 준다 |

---

## 1. IP 대신 이름으로 찾기: DNS

### IP로는 왜 안 될까

2장의 세 가지 Service는 **밖에서 Pod로 들어오는 길**이었습니다.

| 타입 | 접속하는 쪽 |
|---|---|
| ClusterIP | 클러스터 안 (강의 그림의 관리자) |
| NodePort | 노드 IP에 닿는 내부망 사용자 |
| LoadBalancer | 외부 사용자. 클라우드 등이 만든 로드밸런서로 들어온다 |

이번에는 **Pod가 다른 곳으로 나가는 길**입니다. Pod A가 Pod B에 접속해야 하는데, 두 가지가 걸립니다.

- Pod A, Pod B, Service를 **동시에 배포**하면 IP가 그때 정해집니다. Pod A의 설정에 미리 적을 수 없습니다.
- Pod B가 다시 만들어지면 IP가 바뀝니다.

**해결**: 이름을 적습니다. 쿠버네티스는 Service마다 DNS 이름을 만들어 줍니다.[^dns] DNS는 이름을 IP로 바꿔 주는 전화번호부입니다.

![Pod가 DNS에서 Service IP를 알아낸 뒤 접속하는 순서](images/05/01-dns-lookup.png)

### 이름은 이렇게 생겼다

`service1.default.svc.cluster.local`처럼 끝까지 다 쓴 이름을 **FQDN**(Fully Qualified Domain Name)이라고 합니다. 순서대로 `Service 이름`.`Namespace`.`svc`.`클러스터 도메인`입니다.

| 부르는 쪽 | 쓰는 이름 |
|---|---|
| 같은 Namespace의 Pod | `service1` |
| 다른 Namespace의 Pod | `service1.default` |
| 어디서나 | `service1.default.svc.cluster.local` |

짧게 써도 되는 것은 Pod의 `/etc/resolv.conf`에 "뒤에 이것을 붙여서 찾아 봐라"는 목록이 들어 있기 때문입니다. **Namespace가 다르면 짧은 이름으로는 찾지 못합니다.**[^dns]

### 바깥 이름은 누가 찾나

클러스터 DNS(보통 CoreDNS)는 클러스터 이름만 직접 답하고, 나머지는 위쪽 DNS에 넘깁니다.[^coredns] 그래서 Pod에서 사내 서버 이름이나 `github.com`도 찾을 수 있습니다.

![클러스터 DNS가 모르는 이름을 상위 DNS로 넘기는 흐름](images/05/02-dns-chain.png)

> ➕ **보충: Pod에도 DNS 이름이 있지만 쓸모가 적습니다.** 강의에 나온 `20-109-5-11.default.pod.cluster.local`은 IP를 그대로 이름에 넣은 것입니다. **IP를 알아야 이름을 쓸 수 있으니** IP를 모를 때는 도움이 되지 않습니다. 이 문제를 푸는 것이 다음의 Headless Service입니다.

> ➕ **보충: 강의의 Pod 대역 `20.x.x.x`는 따라 하지 마세요.** 사설 IP로 정해진 대역은 `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`뿐입니다.[^rfc1918] 20으로 시작하는 주소는 인터넷에서 실제로 쓰는 공인 IP라, 그 주소의 진짜 서버와 겹칠 수 있습니다. 이 문서의 예시는 `10.244.x.x`로 바꿨습니다.

## 2. 특정 Pod에 바로 붙기: Headless Service

**불편했던 점**: 일반 Service는 뒤에 있는 Pod 중 **아무 데나** 보냅니다. 웹 서버라면 괜찮지만, 주 서버와 복제 서버로 나뉜 DB처럼 **"저 Pod"를 콕 집어야** 할 때는 곤란합니다.

**나온 것**: `clusterIP: None`으로 만든 Service입니다. 머리(대표 IP)가 없다고 해서 **Headless**라고 부릅니다. 대표 IP도 부하 분산도 없고, DNS가 Pod의 IP를 직접 알려 줍니다.[^headless]

![일반 Service는 대표 IP를, Headless Service는 Pod IP 목록을 알려 주는 비교](images/05/03-clusterip-vs-headless.png)

| | 일반 Service (ClusterIP) | Headless Service |
|---|---|---|
| 비유 | 대표 번호로 걸면 아무 상담원이나 받는다 | 직원별 직통 번호가 적힌 전화번호부 |
| Service 이름을 물으면 | Service IP 하나 | 준비된 Pod의 IP 전부 |
| 어느 Pod로 갈지 | 쿠버네티스가 고른다 | 클라이언트가 고른다 |
| Pod 하나를 이름으로 부르기 | 보통 하지 않는다 | `pod4.headless1`처럼 부른다 |

### 만드는 법

```yaml
apiVersion: v1
kind: Service
metadata:
  name: headless1
spec:
  clusterIP: None           # ★ 대표 IP를 만들지 않는다
  selector:
    svc: headless
  ports:
  - port: 80                # Pod가 실제로 쓰는 포트
---
apiVersion: v1
kind: Pod
metadata:
  name: pod4
  labels:
    svc: headless
spec:
  hostname: pod4            # ★ 이 Pod의 이름
  subdomain: headless1      # ★ Headless Service 이름과 똑같이
  containers:
  - name: app
    image: nginx            # 연습용 이미지 (80번 포트)
```

이제 같은 Namespace에서 `pod4.headless1`로 이 Pod를 부를 수 있습니다. 전체 이름은 `pod4.headless1.default.svc.cluster.local`입니다.

**빠뜨리기 쉬운 조건**은 세 가지입니다.[^dns]

- `hostname`을 적어야 합니다. Pod 이름(`metadata.name`)만으로는 DNS에 등록되지 않습니다.
- `subdomain`과 Service 이름이 같고, Namespace도 같아야 합니다.
- Pod가 **준비(Ready) 상태**여야 합니다. 준비 전에도 알려 주려면 Service에 `publishNotReadyAddresses: true`를 적습니다.

> ➕ **보충**
> - 실무에서는 `hostname`과 `subdomain`을 손으로 적기보다 **StatefulSet**을 씁니다. Pod마다 고정된 이름을 붙여 줍니다. [6장](6_Controllers_statefulset_ingress_autoscaler.md)에서 다룹니다.
> - Headless는 중간에서 전달해 주는 것이 없어 **포트를 바꿔 주지도 않습니다.** `port: 80`, `targetPort: 8080`으로 적어도 클라이언트는 Pod의 실제 포트인 8080으로 접속해야 합니다.[^headless]
> - Pod가 바뀌면 IP도 바뀝니다. 클라이언트가 옛 DNS 답을 오래 기억하면 사라진 Pod로 접속합니다.

## 3. Service 뒤에 무엇을 둘까: EndpointSlice와 ExternalName

### Service와 Pod를 잇는 실제 목록

Service에 `selector`를 적으면 쿠버네티스가 맞는 Pod를 찾아 **IP와 포트 목록**을 만듭니다. 강의에서는 이 목록이 **Endpoints**였고, 지금은 **EndpointSlice**입니다.

![selector가 있는 Service에 EndpointSlice가 자동으로 생기는 구조](images/05/04-endpointslice-auto.png)

> ➕ **보충: Endpoints는 쿠버네티스 1.33에서 사용 중단(deprecated)됐습니다.**[^epdep] 아직 동작은 하지만 읽거나 쓰면 경고가 나옵니다. 새로 만들 때는 EndpointSlice를 씁니다.

| | Endpoints (강의) | EndpointSlice (지금) |
|---|---|---|
| Service와 잇는 방법 | **이름**이 Service와 같다 | **라벨** `kubernetes.io/service-name`의 값이 Service 이름이다 |
| 개수 | Service마다 하나 | 여러 개로 나뉜다. 기본은 하나에 100개까지[^eps] |
| 한계 | 1000개를 넘으면 잘린다[^svc] | 조각을 늘려 모두 담는다 |

### 클러스터 밖의 서버를 IP로 연결하기

**불편했던 점**: DB가 클러스터 밖(`192.168.0.60`)에 있습니다. 앱마다 IP를 적어 두면, IP가 바뀔 때 앱을 전부 고쳐 다시 배포해야 합니다.

**해결**: `selector` **없이** Service를 만들고, 목록을 직접 적습니다. 앱은 `external-db`라는 이름만 압니다. IP가 바뀌면 목록만 고칩니다.[^svc]

![selector 없는 Service와 직접 만든 EndpointSlice로 외부 DB에 연결](images/05/05-endpointslice-manual.png)

```yaml
apiVersion: v1
kind: Service
metadata:
  name: external-db
spec:                       # ★ selector가 없다
  ports:
  - name: db
    port: 5432
    targetPort: 5432
---
apiVersion: discovery.k8s.io/v1
kind: EndpointSlice
metadata:
  name: external-db-1       # 이름은 자유. Service 이름으로 시작하는 것이 관례
  labels:
    kubernetes.io/service-name: external-db   # ★ 이 라벨로 Service와 이어진다
addressType: IPv4
ports:
- name: db                  # Service의 포트 이름과 같게
  port: 5432
endpoints:
- addresses:
  - "192.168.0.60"          # 외부 DB의 IP
```

> ➕ **보충**
> - 목록에 **다른 Service의 ClusterIP는 적을 수 없습니다.**[^svc]
> - 직접 적은 목록은 상대가 살아 있는지 확인하지 않습니다. 서버가 죽어도 목록에서 저절로 빠지지 않습니다.
> - 1.22 이후 새로 만든 클러스터에서는 기본 역할 `edit`, `admin`에 EndpointSlice를 쓰는 권한이 없습니다.[^rbac] 원래 갈 수 없는 곳으로 요청을 돌리는 데 악용될 수 있기 때문입니다.[^cve] 403이 나오면 관리자에게 요청합니다.

### 클러스터 밖의 서버를 도메인으로 연결하기: ExternalName

**불편했던 점**: 상대가 IP가 아니라 도메인일 때도 있습니다. 앱이 Google을 쓰다가 GitHub으로 바꾸려면 앱을 다시 배포해야 할까요?

**해결**: `ExternalName` Service에 도메인을 적습니다. DNS가 "그 이름은 별명이고 진짜 이름은 이것"이라고 답합니다. 이런 DNS 기록을 **CNAME**이라고 합니다. 도메인이 바뀌면 Service만 고칩니다.

![ExternalName Service가 DNS에서 별명으로 답하는 순서](images/05/06-externalname.png)

```yaml
apiVersion: v1
kind: Service
metadata:
  name: partner-api
spec:
  type: ExternalName
  externalName: api.example.com   # 도메인만. IP를 적으면 동작하지 않는다
```

강의 그림은 요청이 Service를 **거쳐 가는** 것처럼 보이지만, 실제로는 **이름만 바꿔 주고 접속은 Pod가 직접** 합니다.[^extname]

> ➕ **보충: HTTP와 HTTPS에서는 잘 안 될 수 있습니다.**[^extname] 앱은 `partner-api`로 접속했다고 생각하므로
> - 상대 서버가 처음 보는 이름(`Host: partner-api`)의 요청을 받아 엉뚱하게 응답하거나,
> - 인증서에 적힌 이름(`api.example.com`)과 달라 HTTPS 연결이 실패합니다.
>
> 이럴 때는 도메인을 ConfigMap 같은 설정값으로 빼 두는 편이 간단합니다.

### 무엇을 고를까

| 상황 | 고를 것 |
|---|---|
| Pod 여러 개에 나눠 보낸다 | 일반 Service |
| Pod를 하나하나 골라 접속한다 | Headless Service |
| 바깥 서버의 **IP**를 숨긴다 | selector 없는 Service + EndpointSlice |
| 바깥 서버의 **도메인**을 숨긴다 | ExternalName (HTTP·HTTPS는 주의) |

## 4. 저장 공간을 주문하면 만들어 주기: 동적 프로비저닝

### 2장 복습

- **PV**(PersistentVolume): 실제 저장 공간을 가리키는 오브젝트. 관리자의 영역
- **PVC**(PersistentVolumeClaim): "10Gi가 필요하다"는 신청서. 사용자의 영역
- Pod는 PVC를 쓰고, PVC는 PV와 **1:1로** 연결됩니다.[^pv]

### 불편했던 점과 나온 것

PVC가 들어올 때마다 관리자가 디스크를 만들고 PV를 적어야 합니다. 크기와 접근 방식이 맞는 PV가 없으면 PVC는 계속 기다립니다.

**StorageClass**는 "이런 디스크는 이 프로그램에 맡겨 만든다"고 적어 둔 메뉴판입니다. 실제로 디스크를 만드는 프로그램을 **프로비저너**라고 합니다. PVC를 만들면 디스크와 PV가 자동으로 생깁니다. 이것이 **동적 프로비저닝**입니다.[^dyn]

![미리 만들어 두는 정적 방식과 주문하면 만드는 동적 방식](images/05/07-static-vs-dynamic.png)

강의 자료는 **Longhorn**(노드의 디스크를 묶어 쓰는 저장소)을 예로 듭니다. 설치하면 Longhorn의 Pod와 Service 등이 함께 생깁니다.

```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: fast
provisioner: driver.longhorn.io   # 디스크를 만들 프로그램
parameters:                       # 프로비저너마다 다르다
  numberOfReplicas: "3"           # Longhorn: 복제본 3개
reclaimPolicy: Delete             # PVC를 지웠을 때 (아래에서 설명)
allowVolumeExpansion: true        # 나중에 늘릴 수 있게. 줄이기는 안 된다
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: data
spec:
  storageClassName: fast          # ★ 메뉴 고르기
  accessModes: ["ReadWriteOnce"]
  resources:
    requests:
      storage: 1Gi
```

### storageClassName 세 가지

가장 헷갈리는 부분입니다. **안 적은 것과 빈 문자열은 다릅니다.**[^pv]

![storageClassName 값에 따라 달라지는 PV 선택](images/05/08-storageclass-name.png)

| 적은 값 | 결과 |
|---|---|
| `fast` | `fast` 클래스의 PV를 쓴다. 맞는 것이 없으면 새로 만든다 |
| 적지 않음 | 기본(default) 클래스를 쓴다. 기본 클래스가 없으면 생길 때까지 `Pending`으로 기다릴 수 있다 |
| `""` | 자동으로 만들지 않는다. 클래스 없이 미리 만들어 둔 PV하고만 연결된다 |

기본 클래스는 StorageClass에 `storageclass.kubernetes.io/is-default-class: "true"` 어노테이션을 붙여 정합니다. 여러 개에 붙이면 **가장 최근에 만든 것**이 쓰이니 하나만 두는 것이 좋습니다.[^sc]

> ➕ **보충: PVC를 만들었는데 `Pending`이어도 정상일 수 있습니다.** StorageClass의 `volumeBindingMode`가 `WaitForFirstConsumer`면 **그 PVC를 쓰는 Pod가 생길 때까지** 디스크를 만들지 않습니다. 먼저 만들었다가 Pod가 갈 수 없는 구역에 디스크가 생기는 일을 막기 위해서입니다. 기본값 `Immediate`는 바로 만듭니다.[^sc]

### 접근 방식(Access Mode)

| 이름 | 줄임말 | 뜻 |
|---|:---:|---|
| ReadWriteOnce | RWO | **노드 하나**에서 읽고 쓴다 |
| ReadOnlyMany | ROX | 여러 노드에서 읽기만 한다 |
| ReadWriteMany | RWX | 여러 노드에서 읽고 쓴다 |
| ReadWriteOncePod ➕ | RWOP | **Pod 하나**에서만 읽고 쓴다 (1.29부터 안정 기능, CSI 볼륨만) |

강의는 ROM, RWM으로 줄였지만 `kubectl`에는 **ROX, RWX**로 나옵니다.

**RWO는 "Pod 하나"가 아니라 "노드 하나"입니다.** 같은 노드의 Pod 여러 개는 함께 쓸 수 있습니다. 정말 Pod 하나로 막으려면 RWOP를 씁니다.[^pv]

어떤 방식이 되는지는 저장소마다 다릅니다.

| 저장소 | 되는 방식 |
|---|---|
| hostPath | RWO |
| NFS, CephFS | RWO, ROX, RWX[^pv] |
| Longhorn | RWO, RWX (내부에서 NFS 서버를 띄워 제공)[^longhorn] |
| Google Persistent Disk | RWO, ROX[^gke] |

> ➕ **보충: 강의 이후 저장소 연결 방식이 바뀌었습니다.** 예전에는 저장소별 코드가 쿠버네티스 안에 들어 있었지만, 지금은 **CSI**(Container Storage Interface)라는 공통 규격의 드라이버를 따로 설치합니다. 강의에 나온 것 중 StorageOS는 1.25, GlusterFS는 1.26, CephFS와 RBD는 1.31부터 내장 방식으로 쓸 수 없습니다. AWS EBS(1.27), Azure Disk(1.27), GCE Persistent Disk(1.28)의 내장 드라이버도 빠졌고, 요청은 CSI 드라이버로 넘어갑니다.[^pv] Ceph 자체가 없어진 것이 아니라 **연결하는 방법**이 바뀐 것입니다.

### PV의 상태와 회수 정책

PVC를 지우면 안에 있던 데이터는 어떻게 될까요? PV의 **회수 정책(Reclaim Policy)** 이 정합니다.

![PV가 Available에서 Bound, Released로 바뀌고 회수 정책에 따라 갈리는 흐름](images/05/09-pv-phase.png)

| 정책 | PVC를 지우면 | 기본값인 경우 |
|---|---|---|
| **Retain** | PV는 `Released`로 남고 데이터도 남는다. 다른 PVC가 바로 쓸 수는 없다 | PV를 **직접** 만들었을 때 |
| **Delete** | PV와 실제 디스크를 함께 지운다 | StorageClass로 **자동** 생성했을 때 |
| **Recycle** | 파일을 지우고 다시 `Available`로 돌린다 | 사용 중단(deprecated). 동적 프로비저닝을 쓴다 |

기본값은 API 문서로 확인했습니다.[^pvapi] `Failed`는 자동 회수에 실패한 상태입니다.

**Pod를 지우는 것과 PVC를 지우는 것은 다릅니다.** Pod만 지우면 PVC와 PV는 `Bound` 그대로이고 데이터도 남습니다.

> ⚠️ **자동으로 만든 PV는 기본이 `Delete`입니다.** 실수로 PVC를 지우면 데이터까지 사라집니다. 중요한 데이터는 미리 바꿔 둡니다.[^reclaim]
>
> ```bash
> kubectl patch pv <PV 이름> -p '{"spec":{"persistentVolumeReclaimPolicy":"Retain"}}'
> ```

<details>
<summary>➕ 보충: Pod가 쓰고 있는 PVC를 지우면? / Released된 PV를 다시 쓰려면?</summary>

**쓰고 있는 PVC를 지우면** 바로 지워지지 않고 `Terminating` 상태로 기다립니다. 그 PVC를 쓰는 Pod가 모두 사라져야 실제로 지워지고, 그다음 회수 정책이 적용됩니다.[^pv] `Terminating`으로 멈춰 있다면 아직 쓰는 Pod가 있는지 확인합니다.

**Released된 PV를 다시 쓰려면** 방법이 두 가지입니다.

- PV를 지우고(`Retain`이면 실제 디스크는 남는다) 같은 디스크를 가리키는 PV를 새로 만듭니다.
- PV에서 `claimRef`를 지워 `Available`로 되돌립니다. 이전 데이터가 그대로 있으니, 아무 PVC나 연결되지 않게 PVC의 `volumeName`으로 짝을 지정합니다.
</details>

## 5. 누구인지 확인하기: 인증

### 모든 요청은 API 서버를 거친다

`kubectl`, 웹 화면, Pod 안의 프로그램까지, 클러스터를 조작하는 요청은 모두 **API 서버**로 갑니다. API 서버는 세 가지를 차례로 확인합니다.[^access]

![API 서버의 인증, 인가, Admission Control 세 단계](images/05/10-api-access.png)

| 단계 | 회사 건물에 비유하면 | 묻는 것 | 막히면 |
|---|---|---|:---:|
| ① 인증 | 출입증 확인 | 누구인가? | 401 |
| ② 인가 | 들어갈 수 있는 층 확인 | 이 일을 해도 되는가? | 403 |
| ③ Admission Control | 반입 물품 검사 | 내용이 규칙에 맞는가? | 거부 |

③은 만들기·고치기·지우기 같은 요청에만 적용되고, 단순 조회는 거치지 않습니다. 내용을 **고쳐 주기도** 합니다. 예를 들어 PVC에 기본 StorageClass를 채워 넣는 것이 Admission Control입니다.[^admission]

### 계정은 두 종류

| | 사람 (User) | ServiceAccount |
|---|---|---|
| 쓰는 쪽 | 관리자, 개발자 | Pod 안의 프로그램, 배포 도구 |
| 쿠버네티스에 오브젝트가 있나 | **없다**. 인증서 등 바깥에서 관리한다 | 있다. Namespace에 속한다 |
| 인증 방법 | 인증서, 외부 로그인(OIDC) 등 | 토큰 |

`kubectl create user` 같은 명령은 없습니다. 쿠버네티스는 "우리 CA가 서명한 인증서에 `bob`이라고 적혀 있으니 bob이구나" 하고 믿습니다.[^authn]

### 방법 ① 인증서 (X.509)

**CA**는 인증서에 도장을 찍어 주는 발급 기관입니다. 클러스터마다 자기 CA가 있습니다.

![개인키에서 인증서를 만들어 API 서버에 제시하는 과정](images/05/11-client-cert.png)

- **개인키(key)**: 본인만 갖는 비밀. 밖으로 내보내지 않습니다.
- **인증 요청서(csr)**: "이 이름으로 인증서를 만들어 주세요"라는 신청서
- **인증서(crt)**: CA가 서명한 신분증. `CN`이 사용자 이름, `O`가 그룹이 됩니다.[^authn]
- CA의 인증서(CA crt)는 CA가 스스로 서명해 만듭니다.

이 파일들이 있으면 `kubectl` 없이도 접속할 수 있습니다.

```bash
curl --cacert ca.crt --cert client.crt --key client.key \
  https://192.168.0.30:6443/api/v1/nodes
```

> ➕ **보충: 인증서는 취소할 수 없습니다.** 쿠버네티스는 인증서 폐기를 지원하지 않아, 유출돼도 **만료될 때까지 유효합니다.**[^authn] kubeadm이 만든 클라이언트 인증서의 기본 기간은 1년입니다.[^certs] 특히 관리자 파일(`admin.conf`, `super-admin.conf`)은 나눠 쓰지 말고 사람마다 필요한 권한만 담아 따로 만듭니다.

### 방법 ② kubectl과 kubeconfig

매번 인증서를 적을 수 없으니 파일 하나에 모아 둡니다. 이것이 **kubeconfig**이고, 기본 위치는 `~/.kube/config`입니다.[^kubeconfig]

![kubeconfig의 context가 cluster와 user를 묶는 구조](images/05/12-kubeconfig.png)

```yaml
apiVersion: v1
kind: Config
current-context: context-A        # 지금 쓰는 조합
clusters:                         # 어디로
- name: cluster-A
  cluster:
    server: https://192.168.0.30:6443
    certificate-authority-data: <CA crt>
users:                            # 누구로
- name: admin-A
  user:
    client-certificate-data: <Client crt>
    client-key-data: <Client key>
contexts:                         # 어디로 + 누구로
- name: context-A
  context:
    cluster: cluster-A
    user: admin-A
```

클러스터가 여러 개면 `cluster-B`, `admin-B`, `context-B`를 더하고 골라 씁니다.

```bash
kubectl config current-context          # 지금 어디를 보고 있나
kubectl config use-context context-A    # 바꾸기 (강의 자료의 user-context는 오타)
```

> ⚠️ 엉뚱한 클러스터에 명령을 내리는 사고가 이 부분에서 납니다. 지우거나 고치기 전에 `current-context`를 확인합니다.

<details>
<summary>kubectl proxy: 인증서 없이 http로 접속하기</summary>

```bash
kubectl proxy --port=8001
curl http://localhost:8001/api/v1/nodes
```

프록시가 kubeconfig로 대신 인증해 줘서, 나는 인증서 없이 http로 부를 수 있습니다.

기본값은 **내 컴퓨터(127.0.0.1)에서 온 접속만** 받습니다. `--address`와 강의에 나온 `--accept-hosts`를 바꿔 밖에 열면, **그 포트에 닿는 누구나 내 권한으로** 클러스터를 다룰 수 있습니다. 실습이 아니면 열지 않습니다.[^proxy]
</details>

### 방법 ③ ServiceAccount 토큰

Pod 안의 프로그램은 **ServiceAccount**(SA)로 인증합니다. Namespace를 만들면 `default`라는 SA가 저절로 생기고, Pod에 따로 적지 않으면 이것을 씁니다.[^sa]

**강의와 가장 많이 달라진 부분입니다.** 강의(2019)에서는 SA마다 토큰이 든 Secret이 자동으로 생겼고, 그 토큰은 만료되지 않았습니다. 지금은 이렇습니다.[^saadmin]

![kubelet이 기한 있는 토큰을 받아 Pod에 넣어 주는 순서](images/05/13-sa-token.png)

| | 강의 당시 | 지금 |
|---|---|---|
| SA를 만들면 | 토큰 Secret이 자동으로 생긴다 | 생기지 않는다 (1.24부터) |
| Pod가 받는 토큰 | Secret에 든 토큰 | kubelet이 받아 온 토큰 (1.22부터) |
| 유효 기간 | 만료 없음 | 기본 1시간. 만료 전에 kubelet이 바꿔 준다 |
| Pod를 지우면 | 토큰은 계속 유효하다 | 토큰도 무효가 된다 |

사람이 토큰이 필요하면 직접 발급합니다. 이것도 기한이 있습니다.

```bash
kubectl create token pod-viewer -n nm-01
```

> ➕ **보충**
> - 토큰은 Pod 안의 `/var/run/secrets/kubernetes.io/serviceaccount/token`에 있습니다.[^frompod] 파일이 바뀌므로 **앱은 토큰을 한 번만 읽어 두지 말고 다시 읽어야 합니다.**[^satoken]
> - 쿠버네티스 API를 부를 일이 없는 Pod에는 `automountServiceAccountToken: false`를 적어 토큰을 넣지 않는 것이 안전합니다.[^rbacgood]

**새로 생기는 고민**: 누구인지는 알았습니다. 그러면 이 사람에게 **무엇까지 시킬까요?**

## 6. 할 수 있는 일 정하기: 인가와 RBAC

인가 방식에는 RBAC, ABAC, Webhook, Node 등이 있습니다.[^authz]

| 방식 | 한 줄 설명 |
|---|---|
| **RBAC** | 역할(Role)에 권한을 담고 사람이나 SA에 연결한다. kubeadm으로 만든 클러스터의 기본값이다[^certs] |
| ABAC | 사용자, 자원 같은 속성을 조합한 정책으로 정한다 |
| Webhook | 바깥 서버에 물어보고 정한다 |
| Node | 노드의 kubelet 전용이다 |

### 네 가지 오브젝트

권한 묶음(**Role**)과 그것을 주는 행위(**Binding**)가 나뉘어 있습니다. 역할 하나를 여러 명에게 줄 수 있습니다.

![RoleBinding이 ServiceAccount와 Role을 잇는 구조](images/05/14-role-binding.png)

| | Namespace 하나 | 클러스터 전체 |
|---|---|---|
| 권한 묶음 | Role | ClusterRole |
| 연결 | RoleBinding | ClusterRoleBinding |

- **모두 허용 규칙입니다.** "이것만 금지"는 없습니다. 적지 않은 것은 할 수 없습니다.[^rbac]
- 노드, PV, Namespace처럼 **Namespace에 속하지 않는 자원**은 ClusterRole과 ClusterRoleBinding으로만 줄 수 있습니다.

### ClusterRole을 RoleBinding으로 연결하면

강의 그림의 Namespace B가 이 경우입니다. 권한 **내용**은 ClusterRole에서 가져오지만, **범위**는 RoleBinding이 있는 Namespace로 좁혀집니다.[^rbac]

![같은 ClusterRole도 연결 방법에 따라 범위가 달라지는 비교](images/05/15-clusterrole-scope.png)

Namespace가 20개일 때 똑같은 Role을 20번 만들 필요가 없습니다. ClusterRole 하나를 두고 Namespace마다 RoleBinding만 만듭니다. **범위는 역할이 아니라 연결이 정한다**고 기억하면 됩니다.

### 만드는 법

`nm-01`에서 Pod와 Job을 조회만 할 수 있는 계정입니다.

```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: pod-viewer
  namespace: nm-01
---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: r-01
  namespace: nm-01
rules:
- apiGroups: [""]           # Pod의 apiVersion은 v1 → 그룹이 없으므로 빈 문자열
  resources: ["pods"]
  verbs: ["get", "list"]
- apiGroups: ["batch"]      # Job의 apiVersion은 batch/v1 → batch
  resources: ["jobs"]
  verbs: ["get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: rb-01
  namespace: nm-01          # ★ 권한이 적용되는 곳
roleRef:                    # 어떤 권한을 (만든 뒤에는 바꿀 수 없다)
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: r-01
subjects:                   # 누구에게 (여러 개 가능)
- kind: ServiceAccount
  name: pod-viewer
  namespace: nm-01          # SA가 있는 곳. 다른 Namespace여도 된다
```

Pod에서 쓰려면 Pod의 `spec`에 `serviceAccountName: pod-viewer`를 적습니다.

> ➕ **보충: 강의와 다르게 전용 SA를 만들었습니다.** 강의는 `default` SA에 권한을 연결합니다. 그러면 SA를 따로 적지 않은 **그 Namespace의 모든 Pod가 같은 권한을 갖게 됩니다.**

### 권한을 줄 때 조심할 것

- **`*`를 쓰지 않습니다.** 강의의 `cr-02`처럼 셋 다 `*`면 앞으로 생길 자원까지 모두 다룰 수 있는 관리자 권한입니다.
- **Secret의 `list`는 `get`만큼 위험합니다.** 목록만 보여 주는 것이 아니라 내용까지 나옵니다.
- **Pod를 만들 수 있으면** 그 Namespace의 Secret을 붙이거나 다른 SA로 실행할 수 있습니다. 겉보기보다 큰 권한입니다.
- 미리 준비된 ClusterRole(`view`, `edit`, `admin`)부터 검토합니다. `view`는 Secret을 볼 수 없습니다.

위 내용은 공식 RBAC 문서와 모범 사례에서 확인했습니다.[^rbac][^rbacgood]

## 7. 화면으로 관리하기: Dashboard

강의는 배운 것을 묶어 Dashboard의 보안을 고칩니다.

![누구나 관리자가 되는 방식과 사용자별 권한을 쓰는 방식 비교](images/05/16-dashboard.png)

| | 강의의 AS-IS | 강의의 TO-BE |
|---|---|---|
| 들어가는 길 | NodePort 30000 | API 서버 6443. 브라우저에 클라이언트 인증서(p12)를 등록해야 한다 |
| 로그인 | SKIP 버튼으로 건너뛴다 | 토큰을 넣는다 |
| 문제 | 포트에 닿는 누구나 Dashboard의 권한을 쓴다 | 훨씬 낫지만 토큰의 권한은 여전히 `cluster-admin`이다 |

AS-IS가 위험한 이유는 **세 가지가 겹쳐서**입니다. 밖으로 열려 있고, 로그인이 없고, Dashboard의 SA에 `cluster-admin`이 연결돼 있습니다. 실제로 2018년에 Tesla의 쿠버네티스 관리 화면이 비밀번호 없이 열려 있다가 침입당해 암호화폐 채굴에 쓰였습니다.[^tesla] SKIP 버튼은 Dashboard 1.10.1부터 기본으로 보이지 않습니다.[^skip]

> ➕ **보충: Kubernetes Dashboard는 개발이 끝났습니다.** 관리할 사람이 부족해 2026년 1월 저장소가 보관(archive) 처리됐고[^dashmail], 공식 문서는 새로 설치한다면 **Headlamp**를 고려하라고 안내합니다.[^dash][^dashrepo] 강의에서 배운 보안 원칙은 Headlamp에도 그대로 적용됩니다.

### Headlamp로 해 보기

내 컴퓨터에 앱으로 설치하면 kubeconfig를 그대로 써서, **클러스터에 화면을 열어 둘 필요가 없습니다.** 함께 쓸 화면이 필요하면 클러스터에 설치합니다.[^headlamp]

```bash
# ① 내 컴퓨터에 설치 (macOS)
brew install --cask headlamp

# ② 클러스터에 설치
helm repo add headlamp https://kubernetes-sigs.github.io/headlamp/
helm install headlamp headlamp/headlamp --namespace headlamp --create-namespace
kubectl port-forward -n headlamp svc/headlamp 8080:80   # http://localhost:8080

# ②의 로그인용: 조회만 되는 계정과 토큰
kubectl create serviceaccount ui-viewer -n headlamp
kubectl create clusterrolebinding ui-viewer --clusterrole=view --serviceaccount=headlamp:ui-viewer
kubectl create token ui-viewer -n headlamp
```

공식 설치 예제는 `cluster-admin`을 주지만, 여기서는 조회용 `view`로 바꿨습니다. 실제 변경은 필요한 사람에게만 따로 허용합니다.

## 8. 자주 겪는 문제

| 증상 | 먼저 볼 것 |
|---|---|
| 이름을 찾지 못한다 | 다른 Namespace의 Service를 짧은 이름으로 부르지 않았나 |
| `pod4.headless1`을 찾지 못한다 | `hostname`, `subdomain`을 적었나. Pod가 Ready인가 |
| Service에 접속이 안 된다 | EndpointSlice에 IP가 들어 있나 |
| selector 없는 Service에 `port-forward`가 안 된다 | 정상이다. Pod와 연결되지 않은 주소로는 할 수 없다[^svc] |
| ExternalName으로 HTTPS가 실패한다 | 인증서의 이름이 Service 이름과 다르다 |
| PVC가 `Pending`이다 | `WaitForFirstConsumer`인가. 기본 StorageClass가 있나 |
| PVC가 `Terminating`에서 멈췄다 | 아직 쓰고 있는 Pod가 있나 |
| `401 Unauthorized` | 토큰이나 인증서가 틀렸거나 만료됐다 |
| `403 Forbidden` | 인증은 됐고 권한이 없다. 메시지의 `User`가 예상한 계정인가 |

403의 `User`가 `system:anonymous`면 **인증 정보 없이** 요청한 것입니다. 이런 요청은 401이 아니라 "익명 사용자"로 처리되는 것이 기본입니다.[^authn]

```bash
# DNS: 임시 Pod를 띄워 이름 확인
kubectl run dns-test --rm -it --restart=Never --image=busybox:1.28 \
  -- nslookup headless1.default.svc.cluster.local

# Service 뒤의 IP 목록
kubectl get endpointslices -l kubernetes.io/service-name=service1

# 저장 공간: Events에 이유가 나온다
kubectl get storageclass
kubectl describe pvc data

# 이 SA가 할 수 있나? yes / no
kubectl auth can-i list pods -n nm-01 --as=system:serviceaccount:nm-01:pod-viewer

# Pod가 어떤 SA를 쓰나
kubectl get pod <Pod 이름> -n nm-01 -o jsonpath='{.spec.serviceAccountName}'
```

`--as`로 다른 계정인 척하려면 내 계정에 `impersonate` 권한이 있어야 합니다.

---

## 완성된 그림

![Pod와 사람이 DNS, 저장 공간, API 서버를 쓰는 전체 구조](images/05/17-overview.png)

Pod를 중심으로 보면 세 갈래입니다. **이름은 DNS에 묻고, 저장은 PVC로 신청하고, 클러스터 조작은 API 서버의 확인을 받습니다.** API 서버와 kubelet이 안에서 어떻게 움직이는지는 [7장](7_Architecture_components_network_storage_logging.md)에서 이어집니다.

## 복습 질문

먼저 답해 보고 펼쳐 보세요.

<details>
<summary>1. 외부 DB에 IP로만 접속할 수 있고, 이 IP는 곧 바뀔 수 있다. 앱을 고치지 않으려면?</summary>

`selector` 없는 Service를 만들고, EndpointSlice에 DB의 IP를 직접 적습니다. 둘은 `kubernetes.io/service-name` 라벨로 이어집니다. 앱은 Service 이름만 쓰고, IP가 바뀌면 EndpointSlice만 고칩니다. ExternalName은 도메인만 받으므로 여기에 맞지 않습니다.
</details>

<details>
<summary>2. Headless Service를 만들고 Pod도 떠 있는데 "Pod이름.서비스이름"으로 찾을 수 없다. 이유는?</summary>

Pod에 `hostname`과 `subdomain`이 없을 가능성이 큽니다. Pod의 이름만으로는 DNS에 등록되지 않습니다. `subdomain`은 Headless Service의 이름과 같아야 하고, 같은 Namespace에 있어야 하며, Pod가 Ready여야 합니다.
</details>

<details>
<summary>3. StorageClass로 만든 PVC를, Pod가 쓰는 도중에 실수로 지웠다. 데이터는 어떻게 될까?</summary>

당장은 `Terminating`으로 기다리고 데이터도 남아 있습니다. 하지만 그 PVC를 쓰는 Pod가 모두 사라지면 PVC가 지워지고, 기본 정책이 `Delete`이므로 디스크와 PV도 지워집니다. **Pod를 지우기 전에** PV의 정책을 `Retain`으로 바꾸고 데이터를 백업해야 합니다.
</details>

<details>
<summary>4. Namespace A의 ServiceAccount가 Namespace B의 Pod를 조회해야 한다. RoleBinding은 어디에 둘까?</summary>

**B**에 둡니다. RoleBinding은 자기가 있는 Namespace의 자원에 권한을 줍니다. `subjects`에 A의 ServiceAccount를 `namespace: A`와 함께 적고, `roleRef`에는 B의 Role이나 ClusterRole을 적습니다. ClusterRoleBinding을 쓰면 모든 Namespace가 열려 권한이 지나치게 커집니다.
</details>

<details>
<summary>5. 퇴사자가 관리자 인증서를 가지고 있다. 인증서를 취소하면 될까?</summary>

쿠버네티스는 인증서 폐기를 지원하지 않아 만료될 때까지 유효합니다. 그 사용자나 그룹에 연결된 Binding을 지워 권한을 없앨 수는 있습니다. 하지만 `system:masters` 그룹의 인증서는 RBAC을 거치지 않아 이 방법이 통하지 않습니다.[^rbacgood] 이때는 클러스터의 CA를 교체해야 합니다.[^carotate] 그래서 관리자 인증서를 나눠 주지 않는 것이 먼저입니다.
</details>

## 참고 자료

강의 자료 「[중급편] 기본 오브젝트」(김태민, 인프런)를 바탕으로 했고, 아래 문서로 내용을 확인했습니다. (확인일: 2026-12-28)

[^dns]: [Kubernetes – DNS for Services and Pods](https://kubernetes.io/docs/concepts/services-networking/dns-pod-service/)
[^coredns]: [Kubernetes – Customizing DNS Service](https://kubernetes.io/docs/tasks/administer-cluster/dns-custom-nameservers/)
[^rfc1918]: [RFC 1918 – Address Allocation for Private Internets](https://www.rfc-editor.org/rfc/rfc1918)
[^headless]: [Kubernetes – Service: Headless Services](https://kubernetes.io/docs/concepts/services-networking/service/#headless-services)
[^epdep]: [Kubernetes Blog – Continuing the transition from Endpoints to EndpointSlices](https://kubernetes.io/blog/2025/04/24/endpoints-deprecation/)
[^eps]: [Kubernetes – EndpointSlices](https://kubernetes.io/docs/concepts/services-networking/endpoint-slices/)
[^svc]: [Kubernetes – Service: Services without selectors](https://kubernetes.io/docs/concepts/services-networking/service/#services-without-selectors)
[^cve]: [CVE-2021-25740 – Endpoint & EndpointSlice permissions allow cross-Namespace forwarding](https://github.com/kubernetes/kubernetes/issues/103675)
[^extname]: [Kubernetes – Service: ExternalName](https://kubernetes.io/docs/concepts/services-networking/service/#externalname)
[^pv]: [Kubernetes – Persistent Volumes](https://kubernetes.io/docs/concepts/storage/persistent-volumes/)
[^dyn]: [Kubernetes – Dynamic Volume Provisioning](https://kubernetes.io/docs/concepts/storage/dynamic-provisioning/)
[^sc]: [Kubernetes – Storage Classes](https://kubernetes.io/docs/concepts/storage/storage-classes/)
[^longhorn]: [Longhorn – ReadWriteMany (RWX) Volume](https://longhorn.io/docs/latest/nodes-and-volumes/volumes/rwx-volumes/)
[^gke]: [Google Cloud – Persistent volumes and dynamic provisioning](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/persistent-volumes)
[^pvapi]: [Kubernetes API – PersistentVolume](https://kubernetes.io/docs/reference/kubernetes-api/core/persistent-volume-v1/)
[^reclaim]: [Kubernetes – Change the Reclaim Policy of a PersistentVolume](https://kubernetes.io/docs/tasks/administer-cluster/change-pv-reclaim-policy/)
[^access]: [Kubernetes – Controlling Access to the Kubernetes API](https://kubernetes.io/docs/concepts/security/controlling-access/)
[^admission]: [Kubernetes – Admission Controllers: DefaultStorageClass](https://kubernetes.io/docs/reference/access-authn-authz/admission-controllers/#defaultstorageclass)
[^authn]: [Kubernetes – Authenticating](https://kubernetes.io/docs/reference/access-authn-authz/authentication/)
[^certs]: [Kubernetes – Certificate Management with kubeadm](https://kubernetes.io/docs/tasks/administer-cluster/kubeadm/kubeadm-certs/)
[^kubeconfig]: [Kubernetes – Organizing Cluster Access Using kubeconfig Files](https://kubernetes.io/docs/concepts/configuration/organize-cluster-access-kubeconfig/)
[^proxy]: [Kubernetes – kubectl proxy](https://kubernetes.io/docs/reference/kubectl/generated/kubectl_proxy/)
[^sa]: [Kubernetes – Service Accounts](https://kubernetes.io/docs/concepts/security/service-accounts/)
[^saadmin]: [Kubernetes – Managing Service Accounts](https://kubernetes.io/docs/reference/access-authn-authz/service-accounts-admin/)
[^frompod]: [Kubernetes – Accessing the Kubernetes API from a Pod](https://kubernetes.io/docs/tasks/run-application/access-api-from-pod/)
[^satoken]: [Kubernetes – Configure Service Accounts for Pods](https://kubernetes.io/docs/tasks/configure-pod-container/configure-service-account/)
[^carotate]: [Kubernetes – Manual Rotation of CA Certificates](https://kubernetes.io/docs/tasks/tls/manual-rotation-of-ca-certificates/)
[^authz]: [Kubernetes – Authorization](https://kubernetes.io/docs/reference/access-authn-authz/authorization/)
[^rbac]: [Kubernetes – Using RBAC Authorization](https://kubernetes.io/docs/reference/access-authn-authz/rbac/)
[^rbacgood]: [Kubernetes – Role Based Access Control Good Practices](https://kubernetes.io/docs/concepts/security/rbac-good-practices/)
[^tesla]: [Electrek – Tesla's cloud was hijacked by hackers to mine cryptocurrencies](https://electrek.co/2018/02/20/tesla-cloud-hijacked-hackers-mine-cryptocurrencies/)
[^skip]: [Kubernetes Dashboard v1.10.1 릴리스 노트](https://github.com/kubernetes-retired/dashboard/releases/tag/v1.10.1)
[^dash]: [Kubernetes – Deploy and Access the Kubernetes Dashboard](https://kubernetes.io/docs/tasks/access-application-cluster/web-ui-dashboard/)
[^dashmail]: [SIG UI 메일링 리스트 – Archiving of Kubernetes Dashboard Project](https://groups.google.com/g/kubernetes-sig-ui/c/vpYIRDMysek)
[^dashrepo]: [GitHub – kubernetes-retired/dashboard](https://github.com/kubernetes-retired/dashboard)
[^headlamp]: [Kubernetes Blog – Kubernetes Dashboard to Headlamp: A Step-by-Step Guide](https://kubernetes.io/blog/2026/07/13/kubernetes-dashboard-to-headlamp/)
