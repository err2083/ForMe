# 2. 기본 오브젝트 (Pod, Service, Volume, ConfigMap·Secret, Namespace)

> **한 줄 요약**: Pod는 언제든 사라질 수 있다. 그래서 **접속 주소(Service), 데이터(Volume), 설정(ConfigMap·Secret)을 Pod 밖으로 빼고**, 여러 팀이 함께 쓰도록 **구역과 한도(Namespace·ResourceQuota·LimitRange)** 를 정한다.

[1장](1_Kubernetes_basics_container_pod_service.md)에서 이름만 본 오브젝트를 하나씩 살펴봅니다. `➕ 보충` 표시는 강의 자료에 없어 덧붙인 내용입니다. 2026년 12월의 공식 문서(최신 버전 1.38)로 확인했고, 비유와 "설명용 숫자"는 이해를 돕기 위해 만든 것입니다. IP와 포트는 강의의 예시 값이고, Service IP만 사설 대역으로 바꿨습니다(이유는 [ClusterIP](#clusterip-클러스터-안에서만)에 적었습니다).

## 한눈에 보기

| 순서 | 불편했던 점 | 나온 것 | 핵심 |
|:---:|---|---|---|
| 1 | 컨테이너를 어디에, 얼마나 크게 띄울지 정해야 한다 | Pod | 네트워크를 함께 쓰는 컨테이너 묶음. 이름표와 자원 크기를 적는다 |
| 2 | Pod가 새로 뜰 때마다 IP가 바뀐다 | Service | 바뀌지 않는 접속 지점. 어디까지 열지에 따라 타입을 고른다 |
| 3 | 컨테이너가 다시 뜨면 파일이 사라진다 | Volume | 데이터를 얼마나 오래 남길지에 따라 종류를 고른다 |
| 4 | 개발용, 운영용 이미지를 따로 만들어야 한다 | ConfigMap·Secret | 이미지는 하나만 두고 설정값만 바꿔 넣는다 |
| 5 | 한 팀이 자원을 다 써서 다른 팀이 멈춘다 | Namespace·ResourceQuota·LimitRange | 구역을 나누고, 전체 한도와 하나의 크기를 제한한다 |

---

## 1. Pod: 컨테이너를 담는 상자

### 컨테이너끼리 IP와 포트를 함께 쓴다

Pod는 **한집에 사는 식구**와 비슷합니다. 집 주소(IP)는 하나이고, 방 번호(포트)는 서로 달라야 합니다.

![Pod 안의 두 컨테이너가 IP를 함께 쓰는 구조](images/02/01-pod-network.png)

- 같은 Pod의 컨테이너끼리는 `localhost`로 통신합니다.[^pod]
- 포트도 함께 쓰므로 **두 컨테이너가 같은 포트를 열 수 없습니다.** 먼저 연 쪽만 성공하고, 나중 쪽은 "이미 쓰는 포트"라는 오류를 만납니다.
- Pod IP는 자동으로 정해지고, **Pod가 다시 만들어지면 새 IP를 받습니다.** 보통 클러스터 밖에서는 이 IP로 접속할 수 없습니다.

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: pod-1
spec:
  containers:
  - name: container1
    image: tmkube/p8000
    ports:
    - containerPort: 8000
  - name: container2
    image: tmkube/p8080
    ports:
    - containerPort: 8080     # container1과 달라야 한다
```

> 강의 이미지(`tmkube/p8000`, `p8080`, `init`, `app`)는 2019년에 만든 **amd64용**만 있습니다.[^image] Apple Silicon Mac 같은 arm64 환경에서는 실행되지 않을 수 있습니다.

### Label: 목적에 맞게 골라내는 이름표

**불편했던 점**: Pod가 수십 개가 되면 "운영용만", "웹만" 골라내기 어렵습니다.
**나온 것**: `key: value` 모양의 이름표를 여러 개 붙이고, Service 등이 이름표로 고릅니다.

![이름표 조합으로 Service마다 다른 Pod를 고르는 구조](images/02/02-label-selector.png)

Pod 4처럼 **한 Pod가 여러 Service에 동시에 걸릴 수 있습니다.** `selector`에 이름표를 여러 개 적으면 **모두 맞는 Pod만** 고릅니다.[^label]

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: pod-2
  labels:              # 이름표는 여러 개 붙일 수 있다
    type: web
    lo: dev
spec:
  containers:
  - name: container
    image: tmkube/init
---
apiVersion: v1
kind: Service
metadata:
  name: svc-1
spec:
  selector:
    type: web          # type=web인 Pod를 모두 고른다
  ports:
  - port: 8080
```

```bash
kubectl get pods --show-labels
kubectl get pods -l type=web,lo=production    # 쉼표는 "그리고"
```

### 어느 노드에 띄울까

| 방법 | 적는 곳 | 고르는 기준 |
|---|---|---|
| **직접 고르기** | `nodeSelector` | 노드에 붙은 이름표가 모두 맞는 노드에만 띄운다[^assign] |
| **스케줄러에 맡기기** | `resources.requests` | 요청한 자원이 들어갈 노드 중에서 고른다 |

스케줄러는 먼저 **들어갈 수 없는 노드를 걸러 내고**, 남은 노드에 점수를 매겨 가장 높은 곳을 고릅니다.[^sched]

![남은 메모리가 충분한 노드에 배치하는 과정](images/02/03-scheduler.png)

여기서 "남은 자리"는 실제 사용량이 아니라 **이미 배치된 Pod들의 `requests`를 뺀 값**입니다. 노드가 한가해 보여도 예약이 차 있으면 배치하지 않습니다.[^res]

> **강의와 다른 점**: 강의는 `nodeSelector`에 `hostname: node1`을 씁니다. 이것은 노드에 그 이름표를 **직접 붙였을 때만** 동작합니다. 쿠버네티스가 노드에 미리 붙여 두는 이름표는 `kubernetes.io/hostname`입니다.[^nodelabel]

노드를 고르는 더 세밀한 방법(Affinity, Taint 등)은 [4장](4_Pod_lifecycle_probe_qos_scheduling.md)에서 다룹니다.

### requests와 limits

식당으로 치면 `requests`는 **예약해 둔 자리**, `limits`는 **더 앉을 수 있는 최대 자리**입니다.

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: pod-4
spec:
  nodeSelector:
    kubernetes.io/hostname: node1   # 직접 고를 때만 적는다
  containers:
  - name: container
    image: tmkube/init
    resources:
      requests:          # 이만큼은 자리를 잡아 둔다 (배치 기준)
        memory: 2Gi
        cpu: 500m        # CPU 0.5개
      limits:            # 이만큼까지만 쓴다 (실행 중 상한)
        memory: 3Gi
        cpu: "1"
```

| 자원 | `limits`를 넘으려 하면[^res] | 겉으로 보이는 증상 |
|---|---|---|
| **메모리** | 커널이 컨테이너의 프로세스를 강제 종료할 수 있다 | `OOMKilled`, 재시작 횟수가 늘어난다 |
| **CPU** | 종료하지 않고 쓰는 시간을 제한한다(throttling) | 죽지 않지만 응답이 느려진다 |

- 강의는 메모리를 넘으면 "Pod 종료"라고 적었지만, 정확히는 **컨테이너 안의 프로세스**가 종료됩니다. 그것이 컨테이너의 주 프로세스이고 재시작이 허용돼 있으면 **같은 Pod 안에서 컨테이너만 다시 시작**합니다.
- 넘는 순간 반드시 종료되는 것도 아닙니다. 커널이 메모리 부족을 감지할 때 종료합니다.
- `limits`만 적으면 `requests`도 같은 값으로 채워집니다.

> ➕ **보충: 강의 이후 추가된 기능**
> - **Pod를 다시 만들지 않고 CPU와 메모리를 바꿀 수 있습니다**(in-place resize, 1.35부터 안정).[^resize]
> - 컨테이너마다가 아니라 **Pod 전체**에 자원을 적을 수 있습니다(`spec.resources`, 1.38부터 안정).[^podlevel]

---

## 2. Service: 바뀌지 않는 접속 지점

**불편했던 점**: Pod IP는 계속 바뀌므로 그 IP를 적어 두고 접속할 수 없습니다.
**나온 것**: Service는 고정 주소를 갖고, 이름표가 맞는 Pod로 요청을 보냅니다.
**새로 생기는 고민**: 누구에게까지 열어 줄까? 이것을 `type`으로 정합니다.

### ClusterIP: 클러스터 안에서만

회사의 **내선 번호**와 같습니다. `type`을 적지 않으면 이것이 됩니다.[^svc]

![클러스터 안에서만 접근할 수 있는 ClusterIP](images/02/04-clusterip.png)

> **강의와 다른 점**: 강의의 Service IP `171.96.10.17`은 사설 대역[^rfc1918]이 아니라 **공인 IP 대역**입니다. 그대로 따라 쓰면 인터넷의 실제 주소와 겹칠 수 있어, kubeadm의 기본 Service 대역(`10.96.0.0/12`)[^kubeadm]에 있는 `10.96.10.17`로 바꿨습니다.

```yaml
apiVersion: v1
kind: Service
metadata:
  name: svc-1
spec:
  type: ClusterIP
  selector:
    app: pod
  ports:
  - port: 9000          # Service가 받는 포트
    targetPort: 8080    # Pod로 보내는 포트
```

**쓰는 곳**: DB나 내부 API처럼 밖에서 직접 접속할 필요가 없는 것, 내부 대시보드, 디버깅.

> ➕ **보충: 보통은 IP가 아니라 이름으로 부릅니다.** Service를 만들면 DNS 이름이 생깁니다. 같은 Namespace에서는 `svc-1`, 다른 Namespace에서는 `svc-1.<namespace>`로 접속합니다.[^dns]

### NodePort: 모든 노드에 같은 포트를 연다

건물의 **모든 출입문에 같은 번호의 창구**를 여는 것과 같습니다. 어느 노드로 들어와도 Service로 연결됩니다.

![모든 노드의 같은 포트로 들어와 Service로 가는 흐름](images/02/05-nodeport.png)

```yaml
apiVersion: v1
kind: Service
metadata:
  name: svc-2
spec:
  type: NodePort
  selector:
    app: pod
  ports:
  - port: 9000
    targetPort: 8080
    nodePort: 30000     # 기본 범위 30000~32767. 빼면 자동으로 정해진다
```

Pod가 없는 노드에도 포트가 열립니다. 기본 설정에서는 **노드 1로 들어온 요청이 노드 2의 Pod로 갈 수도 있습니다.**

**쓰는 곳**: 강의는 데모나 임시 연결용으로 권합니다. 사용자가 노드 IP를 알아야 하고, 그 노드가 죽으면 다른 노드 주소로 바꿔 접속해야 하기 때문입니다. 앞에 로드밸런서를 직접 두는 구성에도 쓸 수 있습니다.[^svc]

#### `externalTrafficPolicy`: 들어온 노드의 Pod로만 보내기

![Local 설정에서 Pod가 있는 노드와 없는 노드의 차이](images/02/06-traffic-policy-local.png)

| 값 | 보내는 곳 | 사용자 IP | 주의할 점 |
|---|---|---|---|
| `Cluster` (기본값) | 모든 노드의 Pod | 노드 IP로 바뀌어 보인다 | 노드를 한 번 더 거칠 수 있다 |
| `Local` | **들어온 노드의 Pod만** | **그대로 보인다** | 그 노드에 Pod가 없으면 요청이 버려진다 |

접속한 사용자의 IP를 기록하거나 IP로 차단해야 할 때 `Local`을 씁니다.[^srcip]

### LoadBalancer: 대표 주소 하나로 연다

**남은 고민**: NodePort는 사용자가 노드 IP를 골라야 합니다.
**나온 것**: 앞에 로드밸런서를 두고 **대표 IP 하나**만 알려 줍니다.

![로드밸런서가 여러 노드로 요청을 나누는 흐름](images/02/07-loadbalancer.png)

```yaml
apiVersion: v1
kind: Service
metadata:
  name: svc-3
spec:
  type: LoadBalancer
  selector:
    app: pod
  ports:
  - port: 9000
    targetPort: 8080
```

쿠버네티스에는 **로드밸런서 자체가 들어 있지 않습니다.** AWS, GCP, Azure 같은 클라우드가 만들어 주거나, 직접 운영하는 서버라면 MetalLB 같은 도구를 설치해야 합니다.[^svc] [^metallb]

### 세 타입 비교

| | ClusterIP | NodePort | LoadBalancer |
|---|---|---|---|
| 접속하는 곳 | 클러스터 안 | 노드에 닿을 수 있는 곳 | 로드밸런서에 닿을 수 있는 곳 |
| 접속 주소 | Service IP나 이름 | 노드 IP + 30000번대 포트 | 대표 IP |
| 쓰임 | 내부 통신 | 데모, 임시 연결 | 외부에 정식으로 공개 |
| 따로 필요한 것 | 없음 | 없음 | 클라우드나 MetalLB 등 |

세 타입은 **쌓이는 구조**입니다. NodePort를 만들면 ClusterIP도 생기고, LoadBalancer를 만들면 기본 설정에서는 둘 다 생깁니다.[^svc]

> ➕ **보충: 웹 서비스가 많다면** Service마다 LoadBalancer를 만들지 않고, 앞에 Ingress나 Gateway API를 하나 두어 주소와 경로에 따라 나눕니다. Ingress는 [6장](6_Controllers_statefulset_ingress_autoscaler.md)에서, 네 번째 타입인 ExternalName은 [5장](5_Objects_headless_service_storage_auth_dashboard.md)에서 다룹니다.

---

## 3. Volume: 데이터를 남기기

**불편했던 점**: 컨테이너 안에 쓴 파일은 컨테이너가 다시 뜨면 사라집니다.
**나온 것**: 컨테이너 밖에 저장 공간을 두고 폴더처럼 연결(mount)합니다.

어떤 것을 고를지는 **데이터가 언제까지 남아야 하는지**로 정합니다.

| 종류 | 컨테이너가 재시작하면 | Pod가 지워지면 | Pod가 다른 노드로 가면 |
|---|:---:|:---:|:---:|
| `emptyDir` | 남는다 | **사라진다** | 사라진다 |
| `hostPath` | 남는다 | 노드에 남는다 | **안 보인다** |
| PVC / PV | 남는다 | 남는다 | 저장소에 따라 다르다 |

### emptyDir: Pod 안의 임시 공유 폴더

회의하는 동안만 쓰는 **화이트보드**와 같습니다.

![두 컨테이너가 emptyDir로 파일을 주고받는 구조](images/02/08-emptydir.png)

Pod가 노드에 배치될 때 빈 폴더로 만들어지고, Pod가 지워지면 함께 사라집니다. 컨테이너마다 다른 경로에 연결해도 **내용은 같습니다.**[^emptydir]

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: pod-volume-1
spec:
  containers:
  - name: container1
    image: tmkube/init
    volumeMounts:
    - name: empty-dir         # 아래 volumes의 이름과 같아야 한다
      mountPath: /mount1
  - name: container2
    image: tmkube/init
    volumeMounts:
    - name: empty-dir
      mountPath: /mount2      # 경로는 달라도 같은 폴더다
  volumes:
  - name: empty-dir
    emptyDir: {}
```

**쓰는 곳**: 컨테이너끼리 파일 주고받기, 임시 계산 파일. **지워져도 괜찮은 데이터만** 둡니다.

### hostPath: 노드의 폴더를 그대로 쓴다

![Pod가 다른 노드에서 다시 뜨면 이전 데이터가 보이지 않는 상황](images/02/09-hostpath.png)

Pod가 지워져도 데이터는 노드에 남습니다. 하지만 Pod가 다른 노드에서 다시 만들어지면 **그 노드의 폴더를 보게 됩니다.** 강의에서는 노드를 추가할 때마다 같은 저장소를 직접 연결(mount)하는 방법을 소개합니다. 쿠버네티스가 해 주는 일이 아니라 서버 관리자가 해야 하는 일입니다.

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: pod-volume-2
spec:
  containers:
  - name: container
    image: tmkube/init
    volumeMounts:
    - name: host-path
      mountPath: /mount1
  volumes:
  - name: host-path
    hostPath:
      path: /node-v
      type: Directory     # 노드에 이 폴더가 미리 있어야 한다
```

`type: DirectoryOrCreate`로 바꾸면 폴더가 없을 때 빈 폴더를 만들어 줍니다.[^hostpath]

**쓰는 곳**: 앱의 데이터를 보관하는 용도가 아니라, **노드의 파일을 읽어야 할 때** 씁니다. 예) 노드의 `/var/log`를 읽는 로그 수집기

> ➕ **보충: `hostPath`는 보안 위험이 큽니다.** 노드의 중요한 파일에 접근하는 통로가 될 수 있어, 공식 문서는 피할 수 있으면 쓰지 말고 아래의 `local` PV를 쓰라고 안내합니다. 꼭 써야 한다면 읽기 전용으로 연결합니다.[^hostpath]

### PVC / PV: 저장소를 요청서로 빌린다

**불편했던 점**: 저장소마다 연결 방법이 다른데, 앱 개발자가 그것을 다 알아서 Pod에 적어야 합니다.
**나온 것**: 관리자와 사용자의 역할을 나눕니다.

- **PV(PersistentVolume)**: 관리자가 등록한 **실제 저장소 정보**. 창고에 있는 물건입니다.
- **PVC(PersistentVolumeClaim)**: 사용자가 내는 **요청서**. "1G짜리, 읽고 쓰기용으로 주세요"라고 적습니다.

![PV 등록, PVC 요청, 연결, Pod 사용의 순서](images/02/10-pvc-pv.png)

쿠버네티스가 조건에 맞는 PV를 찾아 PVC와 **1:1로** 묶습니다. 맞는 PV가 없으면 생길 때까지 `Pending`으로 기다립니다.[^pv]

```yaml
apiVersion: v1
kind: PersistentVolume          # ① 관리자가 만든다
metadata:
  name: pv-01
spec:
  capacity:
    storage: 1G
  accessModes:
  - ReadWriteOnce
  local:
    path: /node-v               # 노드에 이 폴더가 미리 있어야 한다
  nodeAffinity:                 # local은 어느 노드의 폴더인지 꼭 적는다
    required:
      nodeSelectorTerms:
      - matchExpressions:
        - key: kubernetes.io/hostname
          operator: In
          values: [node1]
---
apiVersion: v1
kind: PersistentVolumeClaim     # ② 사용자가 만든다
metadata:
  name: pvc-01
spec:
  accessModes:
  - ReadWriteOnce
  resources:
    requests:
      storage: 1G
  storageClassName: ""          # 미리 만든 PV하고만 연결한다
---
apiVersion: v1
kind: Pod                       # ④ PVC 이름만 적어 쓴다
metadata:
  name: pod-volume-3
spec:
  containers:
  - name: container
    image: tmkube/init
    volumeMounts:
    - name: pvc-pv
      mountPath: /volume
  volumes:
  - name: pvc-pv
    persistentVolumeClaim:
      claimName: pvc-01
```

강의의 PV는 노드에 직접 붙인 `node` 이름표를 쓰지만, 여기서는 기본으로 붙어 있는 `kubernetes.io/hostname`으로 바꿨습니다. `local` PV를 쓰는 Pod는 **그 폴더가 있는 노드에만** 배치됩니다. 그래서 노드가 고장 나면 Pod도 실행할 수 없습니다.[^local]

#### 헷갈리기 쉬운 점

| 항목 | 알아 둘 것 |
|---|---|
| `storageClassName: ""` | 빈 값을 적는 것과 **줄을 빼는 것은 다르다.** 빼면 클러스터의 기본 StorageClass가 채워질 수 있어, 만들어 둔 PV와 연결되지 않을 수 있다[^pv] |
| `ReadWriteOnce` | "Pod 하나"가 아니라 **노드 하나**라는 뜻이다. 같은 노드의 Pod 여러 개가 함께 쓸 수 있다. 정말 Pod 하나로 막으려면 `ReadWriteOncePod`를 쓴다(1.29부터 안정, CSI 볼륨만)[^pv] |
| 용량 | 요청보다 큰 PV와 묶일 수 있고, 남는 용량을 다른 PVC가 쓰지 못한다 |
| PVC를 지우면 | 직접 만든 PV는 기본값이 `Retain`이라 데이터가 남는다.[^reclaim] 대신 `Released` 상태가 되어 다른 PVC와 바로 묶이지 않는다 |

매번 관리자가 PV를 만들지 않고 자동으로 만드는 방법(동적 프로비저닝)은 [5장](5_Objects_headless_service_storage_auth_dashboard.md)에서 다룹니다.

> ➕ **보충: 강의 그림의 저장소 중 바뀐 것.** 쿠버네티스에 들어 있던 저장소별 코드가 빠지고, 저장소 회사가 만든 **CSI 드라이버**를 설치하는 방식이 되었습니다.[^voltypes]
>
> | 강의 그림 | 지금 |
> |---|---|
> | AWS (EBS) | 내장 코드는 1.27에서 제거. AWS EBS CSI 드라이버를 쓴다 |
> | Git (`gitRepo`) | 1.35까지만 쓸 수 있었고 이후 제거. 초기화 컨테이너에서 `git clone` 한다 |
> | StorageOS | 1.25에서 제거 |
> | NFS, iSCSI, Local | 그대로 쓸 수 있다 |

---

## 4. ConfigMap과 Secret: 설정을 이미지 밖으로

**불편했던 점**: 개발과 운영은 설정값만 다릅니다. 그런데 값을 이미지 안에 넣으면 **값 하나 때문에 이미지를 두 개** 만들어 관리해야 합니다.
**나온 것**: 이미지는 하나만 만들고, 설정값은 실행할 때 밖에서 넣습니다.

![이미지 하나에 환경별 설정을 넣는 구조](images/02/11-config-separation.png)

| | ConfigMap | Secret |
|---|---|---|
| 담는 것 | 일반 설정값 | 비밀번호, 인증 키 |
| YAML에 적는 값 | 글자 그대로 | `data`에는 Base64로 바꾼 값 |
| 컨테이너가 받는 값 | 그대로 | **원래 값으로 풀려서** 들어간다 |
| 크기 | 1MiB까지[^cm] | 1MiB까지[^secret] |

### 넣는 방법 세 가지

ConfigMap 기준으로 그렸습니다. Secret도 방법은 같습니다.

![환경변수와 파일로 설정을 넣는 세 가지 방법](images/02/12-config-inject.png)

**① 값을 통째로 환경변수로 넣기** (`envFrom`)

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: cm-dev
data:
  SSH: "False"          # ★ 따옴표가 꼭 필요하다
  User: dev
---
apiVersion: v1
kind: Secret
metadata:
  name: sec-dev
data:
  Key: MTIzNA==         # "1234"를 Base64로 바꾼 값
---
apiVersion: v1
kind: Pod
metadata:
  name: pod-1
spec:
  containers:
  - name: container
    image: tmkube/init
    envFrom:
    - configMapRef:
        name: cm-dev
    - secretRef:
        name: sec-dev
```

> **강의와 다른 점**: 강의 화면에는 `SSH: False`로 따옴표가 없습니다. YAML은 이것을 글자가 아니라 참/거짓 값으로 읽는데, `data`에는 글자만 넣을 수 있어서[^cmapi] 오류가 납니다. `True`, `False`, 숫자는 항상 따옴표로 감쌉니다.

**② 파일을 환경변수로 넣기**

```bash
kubectl create configmap cm-file --from-file=./file.txt
kubectl create secret generic sec-file --from-file=./file.txt   # Base64는 자동으로 처리된다
```

파일 이름(`file.txt`)이 key, 파일 내용이 값이 됩니다.

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: file
spec:
  containers:
  - name: container
    image: tmkube/init
    env:
    - name: file              # 환경변수 이름은 새로 정한다
      valueFrom:
        configMapKeyRef:
          name: cm-file
          key: file.txt
```

**③ 파일로 연결하기** (Volume)

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: mount
spec:
  containers:
  - name: container
    image: tmkube/init
    volumeMounts:
    - name: file-volume
      mountPath: /mount       # /mount/file.txt가 생긴다
  volumes:
  - name: file-volume
    configMap:
      name: cm-file
```

### 값을 바꾸면 실행 중인 Pod에도 반영될까

| 넣은 방법 | 자동 반영[^cm] | 할 일 |
|---|---|---|
| ①② 환경변수 | **안 된다** | Pod를 다시 만든다 |
| ③ 볼륨 | **된다.** 단, 바로는 아니고 조금 늦게 바뀐다 | 앱이 파일을 다시 읽어야 효과가 있다 |
| ③에서 `subPath`를 쓴 경우 | 안 된다 | Pod를 다시 만든다 |

Deployment로 띄웠다면 `kubectl rollout restart deployment/<이름>`으로 Pod를 차례로 다시 만들 수 있습니다.

### Secret은 얼마나 안전할까

강의에는 Secret이 **메모리에 저장된다**고 나옵니다. 이것은 반만 맞습니다.

| 위치 | 저장 방식 |
|---|---|
| Pod가 도는 **노드** | 볼륨으로 연결하면 메모리(tmpfs)에만 두고 디스크에 쓰지 않는다[^secret] |
| 클러스터의 **저장소(etcd)** | 원본이 있는 곳. 기본 설정에서는 **암호화하지 않고** 저장한다[^secret] |

- **Base64는 암호화가 아닙니다.** 누구나 되돌릴 수 있으므로, Secret YAML을 그대로 Git에 올리면 비밀번호를 올린 것과 같습니다.
- 그 Namespace에 **Pod를 만들 권한이 있으면 Secret도 읽을 수 있습니다.** Pod에 연결해서 보면 되기 때문입니다.
- 저장소 암호화를 켜고, 접근 권한(RBAC, [5장](5_Objects_headless_service_storage_auth_dashboard.md))을 최소로 주어야 합니다.

<details>
<summary>➕ 보충: Base64로 바꾸기 번거로울 때와 값을 못 바꾸게 할 때</summary>

`data` 대신 `stringData`를 쓰면 글자 그대로 적을 수 있습니다. 저장할 때 자동으로 `data`에 들어갑니다.[^secret]

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: sec-dev
stringData:
  Key: "1234"
```

직접 Base64로 바꿀 때는 `echo -n`을 씁니다. `-n`이 없으면 줄바꿈 글자까지 들어가 비밀번호가 달라집니다.

```bash
echo -n '1234' | base64     # MTIzNA==
```

`immutable: true`를 적으면 값을 바꿀 수 없게 됩니다. 실수로 바꾸는 일을 막아 주며, 바꾸려면 지우고 다시 만들어야 합니다.[^cm]

</details>

---

## 5. Namespace, ResourceQuota, LimitRange

**불편했던 점**: 클러스터의 CPU와 메모리는 모두가 함께 씁니다. 한 팀이 다 써 버리면 다른 팀의 Pod가 뜨지 못합니다.
**나온 것**: 세 가지를 함께 씁니다. 건물에 비유하면 이렇습니다.

| 오브젝트 | 비유 | 하는 일 |
|---|---|---|
| Namespace | 층을 나눈다 | 오브젝트를 팀이나 프로젝트별로 묶는다 |
| ResourceQuota | 층마다 전기 총량을 정한다 | Namespace **전체**의 합계를 제한한다 |
| LimitRange | 기기 하나의 크기를 정한다 | 컨테이너나 Pod **하나**의 크기를 제한한다 |

### Namespace: 구역 나누기

![Namespace를 넘는 Service 선택과 Pod 통신의 차이](images/02/13-namespace.png)

- 같은 Namespace에서는 같은 종류의 **이름이 겹칠 수 없습니다.** Namespace가 다르면 같은 이름을 써도 됩니다.[^ns]
- Service는 **자기 Namespace의 Pod만** 이름표로 고릅니다.
- Pod가 쓰는 ConfigMap[^cm], PVC[^pv]도 같은 Namespace에 있어야 합니다.
- **노드와 PV는 어느 Namespace에도 속하지 않습니다.** 모두가 함께 씁니다.[^ns]
- Namespace를 지우면 **그 안의 것이 모두 지워집니다.**[^nsdel]

```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: nm-1
---
apiVersion: v1
kind: Pod
metadata:
  name: pod-1
  namespace: nm-1        # 적지 않으면 현재 설정된 Namespace (보통 default)
  labels:
    nm: pod1
spec:
  containers:
  - name: container
    image: tmkube/app
```

> **강의 그림의 `?`에 대한 답**: 다른 Namespace의 Pod에 IP로 접속하는 것은 **기본 설정에서 됩니다.** Namespace는 이름을 나누는 구역이지 네트워크를 막는 벽이 아닙니다. 막으려면 NetworkPolicy를 만들어야 하고[^netpol], 이를 지원하는 네트워크 플러그인도 필요합니다.

### ResourceQuota: 구역 전체의 한도

`nm-1`의 메모리 한도를 `requests` 3Gi, `limits` 6Gi로 정하고 Pod를 차례로 만들어 봅니다.

![ResourceQuota가 Pod 생성을 거부하는 두 가지 경우](images/02/14-resourcequota.png)

| Pod | requests | limits | 결과 |
|---|:---:|:---:|---|
| Pod 1 | 2Gi | 4Gi | ✅ 만들어진다 |
| Pod 2 | 없음 | 없음 | ❌ 한도가 걸린 항목은 **반드시 값을 적어야 한다** |
| Pod 3 | 2Gi | 2Gi | ❌ requests 합계가 4Gi가 되어 3Gi를 넘는다 |

```yaml
apiVersion: v1
kind: ResourceQuota
metadata:
  name: rq-1
  namespace: nm-1
spec:
  hard:
    requests.memory: 3Gi
    limits.memory: 6Gi
    pods: "10"             # 개수도 제한할 수 있다 (강의 YAML에는 없는 줄)
```

- **자원**: CPU, 메모리, 저장 용량
- **개수**: Pod, Service, ConfigMap, PVC 등[^rq]
- 한도를 새로 걸거나 낮춰도 **이미 떠 있는 Pod는 그대로** 둡니다.[^rq]

### LimitRange: 하나의 크기와 기본값

**남은 고민**: 전체 한도만 있으면 Pod 하나가 그 한도를 혼자 다 쓸 수 있습니다. 또 매번 값을 적기도 번거롭습니다.

![LimitRange가 기본값을 채우고 검사하는 순서](images/02/15-limitrange.png)

```yaml
apiVersion: v1
kind: LimitRange
metadata:
  name: lr-1
  namespace: nm-1
spec:
  limits:
  - type: Container          # 컨테이너 하나마다 검사한다
    min:
      memory: 1Gi
    max:
      memory: 4Gi
    maxLimitRequestRatio:
      memory: "3"            # limits는 requests의 3배까지
    defaultRequest:          # requests를 안 적었을 때 넣는 값
      memory: 1Gi
    default:                 # limits를 안 적었을 때 넣는 값
      memory: 2Gi
```

| Pod | 적은 값 | 결과 |
|---|---|---|
| Pod 1 | limits 5Gi | ❌ `max` 4Gi를 넘는다 |
| Pod 2 | requests 1Gi, limits 4Gi | ❌ 4배라서 비율 3을 넘는다 |
| Pod 3 | 없음 | ✅ requests 1Gi, limits 2Gi가 채워진다 |

**둘을 함께 쓰는 이유**: LimitRange가 빈 값을 먼저 채워 주므로, ResourceQuota가 있어도 값을 적지 않은 Pod가 거부되지 않습니다.[^lr] 채운 뒤의 합계는 여전히 한도 안에 있어야 합니다.

> ➕ **보충**
> - `type`에는 `Container` 말고 `Pod`(Pod 전체 합계)와 `PersistentVolumeClaim`(저장 용량)도 쓸 수 있습니다.[^lr]
> - 한 Namespace에 LimitRange를 여러 개 만들면 **어느 기본값이 들어갈지 정해져 있지 않습니다.** 기본값은 한 곳에만 둡니다.[^lr]
> - `requests`만 크게 적으면 자동으로 채워진 `limits`보다 커져서 거부될 수 있습니다. 두 값을 함께 적으면 피할 수 있습니다.[^lr]

---

## 자주 겪는 문제와 확인 명령

| 증상 | 흔한 원인 | 확인 명령 |
|---|---|---|
| Pod가 `Pending` | `requests`가 들어갈 노드가 없다, `nodeSelector`에 맞는 노드가 없다, PVC가 연결되지 않았다 | `kubectl describe pod <이름>`의 Events |
| `OOMKilled`로 재시작 | 메모리 `limits`를 넘었다 | `kubectl describe pod <이름>`의 Last State |
| Pod의 컨테이너 하나만 계속 재시작 | 같은 Pod의 다른 컨테이너와 포트가 겹쳤을 수 있다 | `kubectl logs <pod> -c <컨테이너> --previous` |
| `CreateContainerConfigError` | 환경변수로 넣으려는 ConfigMap이나 Secret, 또는 그 안의 key가 없다 | `kubectl describe pod <이름>`의 Events |
| ConfigMap을 바꿨는데 그대로다 | 환경변수로 넣었거나 `subPath`를 썼다 | `kubectl exec <pod> -- printenv <변수 이름>` |
| Deployment는 있는데 Pod가 안 생긴다 | ResourceQuota나 LimitRange가 Pod를 거부했다 | `kubectl describe rs`, `kubectl describe quota` |
| PVC가 `Pending` | 용량, `accessModes`, `storageClassName`이 맞는 PV가 없다 | `kubectl get pv,pvc`, `kubectl describe pvc <이름>` |
| LoadBalancer의 `EXTERNAL-IP`가 `<pending>` | 로드밸런서를 만들어 줄 클라우드나 도구가 없다 | `kubectl describe svc <이름>` |

**Quota로 거부된 경우**가 특히 찾기 어렵습니다. Deployment 자체는 성공으로 나오고, 그 아래 Pod만 만들어지지 않기 때문입니다.[^rq]

**`EXTERNAL-IP`가 `<pending>`인 경우**, 기본 설정에서는 NodePort도 함께 열려 있습니다. 타입을 바꾸지 않아도 `kubectl get svc`에 보이는 30000번대 포트로 `노드 IP:포트`에 접속해 볼 수 있습니다. 직접 운영하는 클러스터라면 MetalLB 등을 설치해야 해결됩니다.[^metallb]

---

## 완성된 그림

![Namespace 안팎의 오브젝트가 Pod에 연결된 전체 구조](images/02/16-overview.png)

가운데의 **Pod는 언제든 새로 만들어질 수 있습니다.** 그래서 오래 남아야 하는 것(주소, 설정, 데이터)은 모두 Pod 밖에 있습니다. ResourceQuota와 LimitRange는 이 Namespace 안에서 쓸 수 있는 양을 정합니다.

이제 남은 고민은 "Pod를 누가 다시 만들어 주나"이고, [3장 컨트롤러](3_Controllers_replicaset_deployment_daemonset_job.md)에서 다룹니다.

## 복습 질문

먼저 답해 보고 펼쳐 보세요.

<details>
<summary>1. 노드의 실제 메모리 사용률은 20%인데 새 Pod가 "메모리 부족"으로 Pending이다. 왜 그럴까?</summary>

스케줄러는 실제 사용량이 아니라 이미 배치된 Pod들의 `requests` 합계를 봅니다. 쓰지는 않지만 예약이 차 있는 상태입니다. `kubectl describe node`의 Allocated resources에서 확인하고, 지나치게 큰 `requests`를 줄이거나 노드를 늘립니다.
</details>

<details>
<summary>2. externalTrafficPolicy를 Local로 바꿨더니 일부 노드로 접속할 때만 실패한다. 왜 그럴까?</summary>

`Local`은 요청이 들어온 노드의 Pod로만 보냅니다. Pod가 없는 노드로 들어온 요청은 다른 노드로 넘기지 않고 버립니다. Pod를 모든 노드에 두거나, 사용자 IP가 필요 없다면 `Cluster`로 되돌립니다.
</details>

<details>
<summary>3. 사용자가 올린 파일을 hostPath에 저장했다. 평소에는 잘 되다가 노드 장애 뒤에 파일이 사라졌다고 한다. 무슨 일일까?</summary>

Pod가 다른 노드에서 새로 만들어져 그 노드의 폴더를 보고 있는 것입니다. 파일은 원래 노드에 남아 있습니다. 여러 노드에서 접근할 수 있는 저장소를 PVC/PV로 연결해야 합니다. `local` PV도 노드 하나에 묶이므로 이 문제의 답이 되지 않습니다.
</details>

<details>
<summary>4. ConfigMap 값을 바꿨는데 앱은 옛 값을 쓴다. 가능한 원인 세 가지는?</summary>

① 환경변수로 넣어서 Pod를 다시 만들어야 한다. ② 볼륨으로 연결했지만 `subPath`를 써서 갱신되지 않는다. ③ 파일은 바뀌었지만 앱이 시작할 때 한 번만 읽는다.
</details>

<details>
<summary>5. ResourceQuota를 새로 건 뒤로 자원 값을 안 적은 Pod가 모두 거부된다. Pod마다 고치지 않고 해결하려면?</summary>

같은 Namespace에 기본값(`defaultRequest`, `default`)을 넣은 LimitRange를 만듭니다. LimitRange가 빈 값을 먼저 채운 뒤 ResourceQuota가 합계를 검사하므로, 한도 안이라면 통과합니다.
</details>

## 참고 자료

강의 자료 「[기초편] 기본 오브젝트」(김태민, 인프런)를 바탕으로 했고, 아래 문서로 내용을 확인했습니다. (확인일: 2026-12-28)

[^pod]: [Kubernetes – Pods: Pod networking](https://kubernetes.io/docs/concepts/workloads/pods/#pod-networking)
[^image]: [Docker Hub – tmkube/init](https://hub.docker.com/r/tmkube/init/tags), [p8000](https://hub.docker.com/r/tmkube/p8000/tags), [p8080](https://hub.docker.com/r/tmkube/p8080/tags), [app](https://hub.docker.com/r/tmkube/app/tags)
[^label]: [Kubernetes – Labels and Selectors](https://kubernetes.io/docs/concepts/overview/working-with-objects/labels/)
[^assign]: [Kubernetes – Assigning Pods to Nodes](https://kubernetes.io/docs/concepts/scheduling-eviction/assign-pod-node/)
[^sched]: [Kubernetes – Kubernetes Scheduler](https://kubernetes.io/docs/concepts/scheduling-eviction/kube-scheduler/)
[^nodelabel]: [Kubernetes – Node Labels Populated By The Kubelet](https://kubernetes.io/docs/reference/node/node-labels/)
[^res]: [Kubernetes – Resource Management for Pods and Containers](https://kubernetes.io/docs/concepts/configuration/manage-resources-containers/)
[^resize]: [Kubernetes – Resize CPU and Memory Resources assigned to Containers](https://kubernetes.io/docs/tasks/configure-pod-container/resize-container-resources/)
[^podlevel]: [Kubernetes – Feature Gates (`PodLevelResources`)](https://kubernetes.io/docs/reference/command-line-tools-reference/feature-gates/#PodLevelResources)
[^svc]: [Kubernetes – Service: Service type](https://kubernetes.io/docs/concepts/services-networking/service/#publishing-services-service-types)
[^rfc1918]: [RFC 1918 – Address Allocation for Private Internets](https://www.rfc-editor.org/rfc/rfc1918.html)
[^kubeadm]: [Kubernetes – kubeadm init (`--service-cidr`)](https://kubernetes.io/docs/reference/setup-tools/kubeadm/kubeadm-init/)
[^dns]: [Kubernetes – DNS for Services and Pods](https://kubernetes.io/docs/concepts/services-networking/dns-pod-service/)
[^srcip]: [Kubernetes – Using Source IP](https://kubernetes.io/docs/tutorials/services/source-ip/)
[^metallb]: [MetalLB](https://metallb.io/)
[^emptydir]: [Kubernetes – Volume Types: emptyDir](https://kubernetes.io/docs/reference/storage/volume-types/#emptydir)
[^hostpath]: [Kubernetes – Volume Types: hostPath](https://kubernetes.io/docs/reference/storage/volume-types/#hostpath)
[^local]: [Kubernetes – Volume Types: local](https://kubernetes.io/docs/reference/storage/volume-types/#local)
[^voltypes]: [Kubernetes – Volume Types: Removed volume types](https://kubernetes.io/docs/reference/storage/volume-types/#removed-volume-types), [gitRepo](https://kubernetes.io/docs/reference/storage/volume-types/#gitrepo)
[^pv]: [Kubernetes – Persistent Volumes](https://kubernetes.io/docs/concepts/storage/persistent-volumes/)
[^reclaim]: [Kubernetes API 소스 – persistentVolumeReclaimPolicy 설명](https://github.com/kubernetes/kubernetes/blob/master/staging/src/k8s.io/api/core/v1/types.go)
[^cm]: [Kubernetes – ConfigMaps](https://kubernetes.io/docs/concepts/configuration/configmap/)
[^cmapi]: [Kubernetes API – ConfigMap v1](https://kubernetes.io/docs/reference/kubernetes-api/core/config-map-v1/)
[^secret]: [Kubernetes – Secrets](https://kubernetes.io/docs/concepts/configuration/secret/)
[^ns]: [Kubernetes – Namespaces](https://kubernetes.io/docs/concepts/overview/working-with-objects/namespaces/)
[^nsdel]: [Kubernetes – Share a Cluster with Namespaces: Deleting a namespace](https://kubernetes.io/docs/tasks/administer-cluster/namespaces/#deleting-a-namespace)
[^netpol]: [Kubernetes – Network Policies](https://kubernetes.io/docs/concepts/services-networking/network-policies/)
[^rq]: [Kubernetes – Resource Quotas](https://kubernetes.io/docs/concepts/policy/resource-quotas/)
[^lr]: [Kubernetes – Limit Ranges](https://kubernetes.io/docs/concepts/policy/limit-range/)
