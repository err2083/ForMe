# 3. 컨트롤러: ReplicaSet, Deployment, DaemonSet, Job, CronJob

> **한 줄 요약**: Pod를 직접 만들면 죽었을 때 아무도 다시 만들어 주지 않는다. **컨트롤러는 Pod를 대신 만들고 지켜보는 관리자**이고, 일의 종류(계속 실행, 노드마다 하나, 한 번 실행, 정해진 시간마다)에 따라 골라 쓴다.

[1장](1_Kubernetes_basics_container_pod_service.md)에서 이름만 본 컨트롤러를 하나씩 살펴봅니다. Service와 이름표(label)는 [2장](2_Objects_pod_service_volume_configmap_namespace.md)에서 다룹니다. `➕ 보충`은 강의 자료에 없어 덧붙인 내용입니다. 기술 내용은 공식 문서로 확인했고, 비유와 "설명용 숫자"는 이해를 돕기 위해 만든 것입니다.

## 한눈에 보기

| 순서 | 불편했던 점 | 나온 것 | 핵심 |
|:---:|---|---|---|
| 1 | Pod가 죽으면 사람이 다시 만들어야 한다 | ReplicaSet | 정한 개수를 유지한다 |
| 2 | ReplicaSet은 새 버전으로 바꿔 주지 않는다 | **Deployment** | ReplicaSet을 바꿔 가며 배포하고 되돌린다 |
| 3 | 노드마다 꼭 하나씩 필요한 프로그램이 있다 | DaemonSet | 노드 수에 맞춰 하나씩 띄운다 |
| 4 | 끝나야 하는 작업까지 계속 다시 살린다 | Job | 성공할 때까지 실행하고 멈춘다 |
| 5 | 그 작업을 매번 손으로 실행한다 | CronJob | 정해진 시간마다 Job을 만든다 |

---

## 1. 컨트롤러가 하는 일

노드 1이 고장 나서 그 위의 Pod가 사라졌다고 해 봅시다. 컨트롤러는 "1개 있어야 하는데 0개"라는 차이를 알아채고 새 Pod를 만듭니다.

![컨트롤러가 사라진 Pod 대신 새 Pod를 만드는 과정](images/03/01-self-healing.png)

옛 Pod가 옮겨 간 것이 아니라 **설계도로 새로 만든 것**입니다.[^lifecycle] 노드 장애는 바로 처리되지 않고 기본 설정에서 5분 넘게 걸립니다([1장](1_Kubernetes_basics_container_pod_service.md)).

강의는 컨트롤러의 역할을 네 가지로 나눕니다.

| 역할 | 하는 일 | 맡는 것 |
|---|---|---|
| Auto Healing | 사라진 Pod를 다시 만든다 | ReplicaSet, DaemonSet 등 |
| Software Update | 새 버전으로 바꾸고, 문제가 있으면 되돌린다 | Deployment |
| Auto Scaling | 바쁘면 Pod 수를 늘린다 | HPA ([6장](6_Controllers_statefulset_ingress_autoscaler.md)) |
| Job | 필요할 때만 Pod를 띄워 일을 끝낸다 | Job, CronJob |

> ➕ **보충: '컨테이너 재시작'과 'Pod 새로 만들기'는 다릅니다.**
> - 프로그램만 죽었다면 그 노드의 kubelet이 **같은 Pod 안에서 컨테이너를 다시 시작**합니다.
> - Pod가 삭제되거나 노드가 죽었다면 컨트롤러가 **Pod를 새로** 만듭니다.[^healing]
>
> 강의 그림의 `Restart`는 앞의 것, `Recreate`는 뒤의 것입니다.

## 2. ReplicaSet: 개수를 유지한다

### 세 가지만 알면 된다

![selector, replicas, template으로 Pod를 관리하는 ReplicaSet](images/03/02-replicaset-parts.png)

| 항목 | 답하는 질문 | 예 |
|---|---|---|
| `selector` | 어떤 Pod를 내 것으로 셀까 | `type: web` |
| `replicas` | 몇 개를 유지할까 (안 적으면 1) | 3 |
| `template` | 부족하면 무엇으로 만들까 | Pod 설계도 |

`template`의 이름표는 `selector`와 맞아야 합니다. 맞지 않으면 API가 거부합니다.[^rs] `replicas`를 바꾸면 Pod 수가 늘거나 줄어드는데, 이것을 **스케일 아웃 / 스케일 인**이라고 합니다. Pod를 미리 만들 필요도 없습니다. ReplicaSet만 만들면 `template`으로 알아서 채웁니다.

### 이름표로 이어져 있다

ReplicaSet과 Pod는 이름표로 느슨하게 이어져 있어서 이런 일이 생깁니다.[^rs]

- **주인 없는 Pod를 데려온다**: 이름표가 맞고 관리하는 컨트롤러가 없는 Pod가 있으면 자기 것으로 셉니다. 이미 개수가 찼다면 데려온 뒤 **바로 지웁니다.** 연습용 Pod의 이름표가 우연히 겹치면 사라질 수 있습니다.
- **이름표를 바꾸면 떨어져 나간다**: 그 Pod는 계속 실행되고, ReplicaSet은 빈자리에 새 Pod를 만듭니다. 문제가 생긴 Pod를 떼어 내 조사할 때 씁니다.
- **ReplicaSet만 지울 수도 있다**: 기본은 Pod까지 함께 지웁니다. `kubectl delete rs <이름> --cascade=orphan`을 쓰면 Pod는 남습니다.

### ReplicationController와 다른 점: selector

ReplicationController는 ReplicaSet의 이전 방식입니다. 공식 문서는 **레거시 API**로 분류하고 Deployment를 권합니다.[^rc] 두 방식의 큰 차이는 `selector`입니다. 이전 방식은 `키=값`이 같은지만 보고, ReplicaSet은 `matchExpressions`로 조건을 더 쓸 수 있습니다.[^rs]

아래는 키가 `A`인 조건이고, Pod1은 `A=1`, Pod2는 `A=2`, Pod3은 `B=2`를 달았습니다.

| 조건 | 뜻 | 골라지는 Pod |
|---|---|---|
| `Exists` | 키 `A`가 있다 | Pod1, Pod2 |
| `DoesNotExist` | 키 `A`가 없다 | Pod3 |
| `In [2, 3]` | `A`의 값이 2나 3이다 | Pod2 |
| `NotIn [2, 3]` | `A`의 값이 2도 3도 아니다 | Pod1, **Pod3** |

`NotIn`은 **키가 아예 없는 Pod도 고릅니다.** 키가 있는 것 중에서만 고르려면 `Exists`를 함께 씁니다.[^labels]

`matchLabels`와 `matchExpressions`를 함께 쓰면 **모두 만족해야** 합니다.[^labels]

![두 조건을 모두 만족하는 Pod만 고르는 selector](images/03/04-selector-and.png)

> **강의와 다르게 쓴 부분**: 강의 그림에는 이 조건에서 `type=db`인 Pod3에도 화살표가 있습니다. 하지만 두 조건은 AND라서 Pod3은 골라지지 않습니다.

<details>
<summary>ReplicaSet YAML 펼쳐 보기</summary>

```yaml
apiVersion: apps/v1
kind: ReplicaSet
metadata:
  name: replica-1
spec:
  replicas: 3
  selector:
    matchLabels:
      type: web
    matchExpressions:
    - {key: ver, operator: Exists}
  template:
    metadata:
      labels:               # ★ 위 두 조건을 모두 만족해야 한다
        type: web
        ver: v1
    spec:
      containers:
      - name: container
        image: nginx:1.28
```

</details>

### 새로 생기는 고민: 버전이 바뀌지 않는다

`template`의 이미지를 v2로 고쳐도 **떠 있는 Pod는 그대로 v1**입니다. 설계도는 새 Pod를 만들 때만 쓰기 때문입니다.[^rs]

![template을 바꿔도 기존 Pod는 그대로인 과정](images/03/03-template-change.png)

그러면 Pod를 하나씩 손으로 지워야 합니다. 이 일을 대신하는 것이 Deployment입니다.

## 3. Deployment: 버전을 바꾸고 되돌린다

### ReplicaSet을 버전마다 하나씩 만든다

![Deployment가 버전마다 ReplicaSet을 만드는 구조](images/03/05-deployment-layers.png)

Deployment는 Pod를 직접 만들지 않습니다. 새 버전용 ReplicaSet을 만들어 늘리고, 옛 ReplicaSet은 줄입니다.

두 ReplicaSet은 모두 `type=app`인 Pod를 고르는데 왜 섞이지 않을까요? Deployment가 `template` 내용으로 만든 값을 **`pod-template-hash` 이름표**로 붙여 주기 때문입니다(그림의 `hash`). 이 이름표는 직접 고치면 안 됩니다.[^deploy]

`replicas`만 바꾸는 것은 배포가 아닙니다. **`template`이 바뀔 때만** 새 ReplicaSet이 생깁니다.[^deploy]

### 방식 ① Recreate: 모두 끄고 새로 띄운다

![v1을 모두 끈 뒤 v2를 띄우는 Recreate](images/03/06-recreate.png)

자원을 더 쓰지 않지만 **중단 시간(downtime)** 이 생깁니다. 두 버전이 함께 떠 있으면 안 될 때 씁니다.

### 방식 ② RollingUpdate: 조금씩 바꾼다 (기본값)

`replicas: 2`이고 나머지는 기본 설정일 때입니다.

![Pod 2개를 하나씩 v2로 바꾸는 RollingUpdate](images/03/07-rolling-update.png)

**새 Pod를 먼저 띄우고**, 준비되면 옛 Pod를 지웁니다. 2개일 때 왜 이 순서가 되는지는 두 설정으로 계산할 수 있습니다.[^deploy]

| 설정 | 뜻 | 기본값 | 2개일 때 |
|---|---|:---:|---|
| `maxSurge` | 몇 개까지 **더** 띄울까 | 25% (올림) | 0.5 → **1개** 더 |
| `maxUnavailable` | 몇 개까지 **모자라도** 될까 | 25% (내림) | 0.5 → **0개** |

그래서 늘 2개 이상이 응답하고, 잠시 3개까지 늘어납니다. 종료 중인 Pod는 이 계산에서 빠지므로 실제로는 더 많아 보일 수 있습니다.[^deploy]

교체하는 동안 Service는 v1과 v2 모두에 요청을 보냅니다. 두 버전이 함께 떠 있어도 괜찮아야 합니다.

### 방식 ③ Blue/Green: 두 벌을 띄우고 한 번에 바꾼다

![Service의 selector를 바꿔 v2로 전환하는 Blue/Green](images/03/08-blue-green.png)

Deployment를 두 개 만들고 Service의 `selector`를 `ver=v1`에서 `ver=v2`로 바꿉니다.[^bluegreen] 문제가 있으면 다시 `v1`로 돌리면 됩니다. 대신 전환하는 동안 자원이 두 배로 듭니다.

### 방식 ④ Canary: 일부에게 먼저 보여 준다

**Pod 개수로 나누기**: 두 버전에 같은 이름표를 달고 Service 하나로 묶습니다. 요청은 대략 Pod 수의 비율로 나뉩니다.[^canary]

![Pod 개수 비율로 요청을 나누는 Canary](images/03/09-canary.png)

**경로로 나누기**: 강의 방식입니다. Service도 버전마다 두고, 앞의 Ingress가 주소를 보고 보냅니다. 시험할 사람만 `/v2/app`으로 접속하고, 확인이 끝나면 `/app`이 v2로 가도록 바꿉니다.

![Ingress가 주소에 따라 버전을 나누는 구조](images/03/10-canary-ingress.png)

Ingress는 [6장](6_Controllers_statefulset_ingress_autoscaler.md)에서 다룹니다.

### 네 방식 비교

v1 2개를 v2 2개로 바꿀 때의 Pod 수입니다.

| 방식 | 중단 | 교체 중 Pod 수 | 만드는 방법 | 어울리는 때 |
|---|:---:|:---:|---|---|
| Recreate | 있음 | 2 → 0 → 2 | Deployment 설정 | 두 버전이 함께 뜨면 안 될 때 |
| RollingUpdate | 없음 | 2 → 3 → 2 | Deployment 설정 (기본값) | 대부분의 서비스 |
| Blue/Green | 없음 | 2 → 4 → 2 | Deployment 2개 + Service | 바로 되돌릴 수 있어야 할 때 |
| Canary | 없음 | v2를 띄운 만큼 추가 | Deployment 2개 + Service나 Ingress | 일부에게 먼저 시험할 때 |

"중단 없음"은 저절로 되지 않습니다. 새 Pod가 **요청을 받을 준비가 됐는지** 알려 주는 `readinessProbe`가 없으면, 앱이 다 뜨기 전에 준비된 것으로 보고 요청을 보냅니다[^probe]([4장](4_Pod_lifecycle_probe_qos_scheduling.md)).

### 핵심 YAML

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: deployment-1
spec:
  replicas: 2
  selector:
    matchLabels:
      type: app               # 만든 뒤에는 바꿀 수 없다
  strategy:
    type: RollingUpdate       # 또는 Recreate (이때는 아래 rollingUpdate를 지운다)
    rollingUpdate:
      maxSurge: 1             # 1개까지 더 띄운다
      maxUnavailable: 0       # 모자라는 것은 허용하지 않는다
  minReadySeconds: 10         # 준비되고 10초 동안 멀쩡해야 다음으로 넘어간다
  revisionHistoryLimit: 5     # 옛 ReplicaSet을 5개까지 보관 (기본값 10)
  template:
    metadata:
      labels:
        type: app             # ★ selector, Service와 같아야 한다
    spec:
      containers:
      - name: container
        image: nginx:1.28
        ports:
        - containerPort: 80
        readinessProbe:       # 이 확인을 통과해야 요청을 받는다
          httpGet:
            path: /
            port: 80
---
apiVersion: v1
kind: Service
metadata:
  name: svc-1
spec:
  selector:
    type: app                 # 버전을 적지 않아 v1과 v2 모두에 보낸다
  ports:
  - port: 8080
    targetPort: 80
```

- `minReadySeconds`: 강의의 10초는 교체 과정을 눈으로 보기 좋습니다. 실제로는 **뜨자마자 죽는 Pod**를 걸러 냅니다. 기본값은 0입니다.
- `revisionHistoryLimit`: 0으로 두면 되돌릴 수 없습니다. 강의처럼 1이면 바로 전 버전까지만 남습니다.[^deploy]

### 배포하고 되돌리기

```bash
kubectl set image deployment/deployment-1 container=nginx:1.29   # 새 버전 배포
kubectl rollout status deployment/deployment-1                    # 진행 상황
kubectl rollout history deployment/deployment-1                   # 지난 버전 목록
kubectl rollout undo deployment/deployment-1                      # 바로 전으로
kubectl rollout undo deployment/deployment-1 --to-revision=2      # 고른 버전으로
```

되돌리기는 옛 ReplicaSet을 다시 늘리는 것이고, 이때도 정한 방식(RollingUpdate 등)대로 차례로 바뀝니다. **되돌아가는 것은 `template`뿐**입니다. `replicas`나 DB 데이터는 돌아가지 않습니다.[^deploy]

> ➕ **보충: 되돌린 뒤에는 YAML 파일도 고치세요.** `rollout undo`는 클러스터만 바꿉니다. 파일에 문제의 버전이 남아 있으면 다음 `kubectl apply` 때 다시 배포됩니다.

## 4. DaemonSet: 노드마다 하나씩

ReplicaSet은 개수만 맞춥니다. 노드 1에 2개, 노드 2에 1개, 노드 3에는 0개일 수도 있습니다. 그런데 **로그 수집기처럼 노드마다 꼭 있어야 하는 프로그램**이 있습니다. 건물 층마다 소화기를 하나씩 두는 것과 비슷합니다.

DaemonSet에는 `replicas`가 없습니다. 노드가 늘면 Pod도 늘고, 노드가 빠지면 함께 정리됩니다.[^ds] `nodeSelector`를 쓰면 이름표가 맞는 노드에만 띄웁니다.

![이름표가 맞는 노드에만 Pod를 하나씩 띄우는 DaemonSet](images/03/11-daemonset.png)

| 쓰는 곳 | 예 |
|---|---|
| 모니터링 | Prometheus의 `node_exporter` (노드의 CPU, 메모리 등을 알려 준다)[^exporter] |
| 로그 수집 | Fluentd |
| 스토리지 | 노드마다 필요한 저장소 프로그램 |

> **강의와 다르게 쓴 부분**: 강의에는 Prometheus와 GlusterFS 로고가 있습니다. 노드마다 띄우는 것은 보통 Prometheus 서버가 아니라 `node_exporter`입니다. 쿠버네티스에 내장됐던 `glusterfs` 볼륨은 1.26에서 제거됐습니다.[^gluster]

### 특정 노드의 Pod에 접속하기

![hostPort와 externalTrafficPolicy Local로 노드의 Pod에 접속하는 방법](images/03/12-daemonset-access.png)

| 방법 | 동작 | 주의할 점 |
|---|---|---|
| ① `hostPort: 18080` | 노드의 18080 포트를 그 노드의 Pod에 바로 잇는다 | 같은 포트는 노드에 하나만 쓸 수 있다. 꼭 필요할 때만 쓰라고 권한다[^good] |
| ② NodePort Service + `externalTrafficPolicy: Local` | 접속한 노드에 있는 Pod로만 보낸다 | 그 노드에 준비된 Pod가 없으면 **전달하지 않는다**[^vip] |

②에서 기본값인 `Cluster`를 쓰면 어느 노드로 접속해도 다른 노드의 Pod로 갈 수 있습니다. `Local`은 접속한 사용자의 IP도 그대로 보여 줍니다.[^srcip]

```yaml
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: daemonset-1
spec:
  selector:
    matchLabels:
      type: app
  template:
    metadata:
      labels:
        type: app
    spec:
      nodeSelector:
        kubernetes.io/os: linux   # 이 이름표가 있는 노드에만 띄운다
      containers:
      - name: container
        image: nginx:1.28
        ports:
        - containerPort: 80
          hostPort: 18080         # ① 노드IP:18080 → 이 Pod의 80
---
apiVersion: v1
kind: Service
metadata:
  name: svc-daemon
spec:
  type: NodePort
  externalTrafficPolicy: Local    # ② 접속한 노드의 Pod로만 보낸다
  selector:
    type: app
  ports:
  - port: 8080
    targetPort: 80
    nodePort: 30000
```

두 방법을 한 파일에 모았지만, 실제로는 하나만 고르면 됩니다. 강의의 `os: centos`는 노드에 직접 붙인 이름표입니다(`kubectl label node <노드> os=centos`).

> ➕ **보충: DaemonSet이 Deployment와 다르게 움직이는 점**
> - **다른 노드로 옮기지 않는다**: 노드가 죽어도 그 몫의 Pod를 다른 노드에 띄우지 않습니다. 노드마다 하나가 목표이기 때문입니다.
> - **업데이트는 옛 Pod를 먼저 지운다**: 기본값이 `maxUnavailable: 1`, `maxSurge: 0`이라 노드마다 잠깐 비는 시간이 생깁니다.[^dsupdate]
> - **컨트롤 플레인에는 없을 수 있다**: 컨트롤 플레인 노드에는 보통 Pod를 막는 표시(taint)가 있어서, 거기에도 띄우려면 `tolerations`를 적어야 합니다.[^ds] taint는 [4장](4_Pod_lifecycle_probe_qos_scheduling.md)에서 다룹니다.

## 5. Job: 끝나면 멈춘다

DB 백업처럼 **끝나는 것이 정상인 작업**을 ReplicaSet으로 돌리면, 끝날 때마다 다시 실행됩니다. 같은 Pod라도 누가 만들었는지에 따라 이렇게 달라집니다.

| 만든 방법 | 노드가 죽으면 | 프로그램이 정상 종료하면 |
|---|---|---|
| Pod를 직접 생성 | 다시 만들어 주지 않는다 | `restartPolicy`를 따른다 (기본값은 다시 시작) |
| ReplicaSet | 다른 노드에 새로 만든다 | **다시 시작**한다 |
| **Job** | 새 Pod로 다시 시도한다 | **그대로 끝낸다** |

끝난 Pod는 `Completed`로 남아 로그를 볼 수 있습니다.[^job] 프로세스는 끝났으므로 CPU와 메모리를 쓰지 않습니다.

### 여러 번, 나눠서 실행하기

![6개를 2개씩 나눠 실행하는 Job](images/03/13-job-parallel.png)

| 설정 | 뜻 | 기본값 |
|---|---|:---:|
| `completions` | 몇 번 **성공**해야 끝인가 | 1 |
| `parallelism` | 한 번에 몇 개까지 실행할까 | 1 |
| `activeDeadlineSeconds` | Job **전체**의 제한 시간 | 없음 |
| `backoffLimit` | 몇 번까지 다시 시도할까 | 6 |
| `ttlSecondsAfterFinished` | 끝난 뒤 몇 초 지나면 지울까 | 지우지 않음 |

그림은 이해하기 쉽게 두 개가 동시에 끝나는 모습입니다. 실제로는 하나가 끝나는 대로 다음 Pod를 띄웁니다.

제한 시간을 넘기면 실행 중인 Pod를 종료하고 Job은 `Failed`가 됩니다. 이미 실패한 Job은 자동으로 다시 시작되지 않습니다.[^job]

```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: job-1
spec:
  completions: 6
  parallelism: 2
  activeDeadlineSeconds: 120       # Pod 하나가 아니라 Job 전체의 시간
  ttlSecondsAfterFinished: 3600    # 끝나고 1시간 뒤 Job과 Pod를 지운다
  template:
    spec:
      restartPolicy: Never         # Never 또는 OnFailure만 쓸 수 있다
      containers:
      - name: container
        image: busybox:1.37
        command: ["sh", "-c", "echo start; sleep 20; echo end"]
```

`selector`는 적지 않습니다. 자동으로 만들어 줍니다.

| `restartPolicy` | 실패하면 | 특징 |
|---|---|---|
| `Never` | **새 Pod**를 만든다 | 실패한 Pod가 남아 원인을 찾기 쉽다 |
| `OnFailure` | **같은 Pod** 안에서 컨테이너를 다시 시작한다 | 재시도 한도에 닿으면 Pod가 종료돼 로그를 놓칠 수 있다 |

> ➕ **보충: 같은 작업이 두 번 실행될 수 있습니다.** `completions: 1`이어도 드물게 두 번 시작될 수 있다고 공식 문서가 밝힙니다.[^job] 두 번 실행돼도 결과가 같도록(**멱등**) 만들어야 합니다. 예를 들어 메일을 보내기 전에 "이미 보냈는지" 기록을 확인합니다.

> **강의 예제 주의**: 강의의 `tmkube/init` 이미지는 기본 명령이 `/usr/sbin/init`입니다.[^initimg] 시스템을 계속 띄워 두는 프로그램이라 '끝나는 작업'의 예로는 맞지 않습니다. 슬라이드의 YAML에는 `command`가 없어서, 위 예제에는 끝나는 명령을 직접 적었습니다.

## 6. CronJob: 정해진 시간마다 Job을 만든다

![CronJob이 Job을 만들고 Job이 Pod를 만드는 구조](images/03/14-cronjob-layers.png)

CronJob은 **Job을 만들기만** 하고, Pod는 각 Job이 관리합니다.[^cron] 정기 백업, 업데이트 확인, 예약 메일 발송에 씁니다.

```yaml
apiVersion: batch/v1
kind: CronJob
metadata:
  name: cron-job
spec:
  schedule: "0 3 * * *"            # 매일 03:00
  timeZone: "Asia/Seoul"           # 적지 않으면 컨트롤 플레인의 시간대
  concurrencyPolicy: Forbid        # 이전 작업이 안 끝났으면 새로 시작하지 않는다
  startingDeadlineSeconds: 600     # 10분 넘게 늦었으면 그 회차는 건너뛴다
  jobTemplate:                     # 여기부터는 Job과 같다
    spec:
      template:
        spec:
          restartPolicy: Never
          containers:
          - name: container
            image: busybox:1.37
            command: ["sh", "-c", "date; echo backup"]
```

`schedule`은 왼쪽부터 **분, 시, 일, 월, 요일**입니다. 강의의 `*/1 * * * *`는 매분입니다.

### 이전 작업이 아직 안 끝났다면: concurrencyPolicy

![이전 Job이 실행 중일 때 세 가지 정책의 동작](images/03/15-concurrency-policy.png)

| 정책 | 어울리는 때 |
|---|---|
| `Allow` (기본값) | 겹쳐도 괜찮은 작업. 작업이 계속 밀리면 Job이 쌓이니 주의한다 |
| `Forbid` | 겹치면 안 되는 작업. 예) 같은 DB를 백업 |
| `Replace` | 최신 결과만 필요한 작업. 예) 상태 확인 |

> **`Forbid`의 '건너뛰기'는 완전히 버리는 것이 아닙니다.** 건너뛴 뒤 이전 Job이 끝나면, 다음 예정 시간이 되기 전이라도 **놓친 실행 중 가장 최근 1번을 곧바로 시작할 수 있습니다.** `startingDeadlineSeconds`를 적었다면 그 시간 안에 있을 때만 시작합니다.[^cron][^cronsrc]
>
> 예) 매분 실행하는 작업이 1분 30초 걸린다면: 1분에 시작 → 2분 실행은 건너뜀 → 2분 30초에 끝나자마자 2분 몫을 시작

### 잠시 멈추기와 직접 실행하기

```bash
kubectl patch cronjob cron-job -p '{"spec":{"suspend":true}}'    # 일시 정지
kubectl patch cronjob cron-job -p '{"spec":{"suspend":false}}'   # 다시 시작
kubectl create job manual-1 --from=cronjob/cron-job              # 지금 한 번 실행
```

- 정지해도 **이미 실행 중인 Job은 멈추지 않습니다.**
- 정지를 풀 때, `startingDeadlineSeconds`가 없으면 그동안 놓친 실행 중 **가장 최근 1번이 바로 시작됩니다.** 낮에 풀었다가 새벽 작업이 돌 수 있으니 주의합니다.[^cron]

> ➕ **보충**
> - `timeZone`은 1.27부터 정식 기능입니다. `schedule` 안에 `TZ=`를 적는 방법은 지원하지 않습니다.[^cron]
> - 끝난 Job은 성공 3개, 실패 1개까지만 남습니다(기본값). 오래 봐야 하는 로그는 따로 모읍니다.[^cron]
> - 옛 예제의 `batch/v1beta1`은 1.25에서 없어졌습니다. `batch/v1`을 씁니다.[^deprecation]

---

## 어떤 컨트롤러를 쓸까

![작업의 성격에 따라 컨트롤러를 고르는 순서](images/03/16-choose.png)

| | Deployment | DaemonSet | Job | CronJob |
|---|---|---|---|---|
| Pod 수 | `replicas` | 대상 노드 수 | `completions`, `parallelism` | Job마다 정한다 |
| 정상 종료하면 | 다시 시작 | 다시 시작 | 완료 | 완료 |
| `restartPolicy` | `Always`만 | `Always`만 | `Never`, `OnFailure` | `Never`, `OnFailure` |
| 직접 만드는 것 | ReplicaSet | Pod | Pod | Job |
| 예 | 웹, API 서버 | 로그 수집기 | 데이터 이전 | 매일 밤 백업 |

ReplicaSet은 보통 직접 만들지 않고 Deployment에 맡깁니다.[^rs]

## 실무에서 자주 겪는 문제

### 배포가 끝나지 않는다

새 이미지 이름을 틀리면 새 Pod는 뜨지 못하고 옛 Pod는 그대로 남습니다. 기본 설정에서 3개짜리 서비스라면 옛 Pod 3개가 계속 응답하므로 **서비스는 유지됩니다.**

쿠버네티스는 기본 10분(`progressDeadlineSeconds: 600`) 동안 진전이 없으면 실패로 **표시만** 합니다. 자동으로 되돌리지 않습니다.[^deploy]

| 순서 | 확인할 것 | 명령 |
|:---:|---|---|
| 1 | 어디서 멈췄나 | `kubectl rollout status deployment/<이름>` |
| 2 | 새 ReplicaSet의 Pod가 준비됐나 | `kubectl get rs,pods` |
| 3 | 왜 못 떴나 | `kubectl describe pod <새 Pod>`의 Events |
| 4 | 떴다가 죽는다면 | `kubectl logs <새 Pod> --previous` |
| 5 | 급하면 되돌린다 | `kubectl rollout undo deployment/<이름>` |

| 새 Pod의 상태 | 흔한 원인 |
|---|---|
| `ImagePullBackOff` | 이미지 이름이나 태그가 틀림, 저장소 권한 없음 |
| `CrashLoopBackOff` | 앱이 오류로 종료, 설정값 누락 |
| `Pending` | 노드에 자원이 모자람 |
| `Running`인데 `0/1` | `readinessProbe` 실패 |
| Pod가 아예 없음 | ResourceQuota 초과. `kubectl describe rs <이름>`에서 확인 |

### 그 밖의 문제

| 증상 | 원인과 해결 |
|---|---|
| Pod를 지워도 계속 생긴다 | 컨트롤러가 다시 만든다. 컨트롤러를 지우거나 `replicas`를 0으로 줄인다 |
| ConfigMap을 바꿨는데 그대로다 | `template`이 바뀌지 않아 배포가 일어나지 않는다. 환경 변수로 넣은 값은 `kubectl rollout restart deployment/<이름>`으로 Pod를 바꿔야 반영된다[^cm] |
| `selector`를 고치면 오류가 난다 | 만든 뒤에는 바꿀 수 없다. 새로 만들어야 하고, 그냥 지우면 Pod도 함께 사라진다[^deploy] |
| `apply`할 때마다 Pod 수가 돌아간다 | YAML의 `replicas`가 덮어쓴다. HPA를 쓴다면 `replicas`를 적지 않는다[^deploy] |
| CronJob이 제시간에 안 돈다 | `kubectl describe cronjob <이름>`의 Events와 `suspend`, `timeZone`을 확인한다 |

---

## 완성된 그림

![Deployment, DaemonSet, CronJob이 Pod를 관리하는 전체 구조](images/03/17-overview.png)

왼쪽부터 **계속 실행하는 서비스**, **노드마다 필요한 프로그램**, **끝나는 작업**입니다. 컨트롤러가 컨트롤러를 관리하기도 합니다(Deployment → ReplicaSet, CronJob → Job). 각자 맡은 일만 하고, 위 단계가 필요한 기능을 더합니다.

## 복습 질문

먼저 답해 보고 펼쳐 보세요.

<details>
<summary>1. ReplicaSet의 template을 v2로 바꿨다. 떠 있던 v1 Pod 3개는 어떻게 될까?</summary>

그대로 v1입니다. `template`은 새 Pod를 만들 때만 씁니다. Pod를 하나 지우면 빈자리에 v2가 생깁니다. 자동으로 바꾸려면 Deployment를 씁니다.
</details>

<details>
<summary>2. replicas가 4이고 기본 설정으로 RollingUpdate 하면, 응답 가능한 Pod는 최소 몇 개, 전체는 최대 몇 개일까?</summary>

4의 25%는 1입니다. `maxUnavailable`이 1이므로 최소 3개, `maxSurge`가 1이므로 최대 5개입니다(종료 중인 Pod는 빼고 셉니다). 한 개도 줄이고 싶지 않으면 `maxUnavailable: 0`으로 정합니다.
</details>

<details>
<summary>3. 실행 중인 Pod의 이름표를 바꿔 ReplicaSet의 selector에서 벗어나게 하면?</summary>

그 Pod는 ReplicaSet의 관리에서 벗어난 채 계속 실행됩니다. ReplicaSet은 하나가 모자란다고 보고 새 Pod를 만듭니다. 그래서 전체 Pod는 하나 늘어납니다. Service의 selector에서도 벗어났다면 요청은 더 받지 않습니다.
</details>

<details>
<summary>4. Pod 하나가 20초 걸리는 작업을 completions 6, parallelism 2, activeDeadlineSeconds 30으로 실행하면?</summary>

실패합니다. 2개씩 3번이면 적어도 60초가 필요한데 제한은 Job 전체에 30초입니다. 처음 2개는 성공하고, 다음 2개는 실행 중에 종료되며, Job은 `Failed`(`DeadlineExceeded`)가 됩니다.
</details>

<details>
<summary>5. 노드가 3개인 클러스터에서 노드 하나가 죽었다. Deployment의 Pod와 DaemonSet의 Pod는 각각 어떻게 될까?</summary>

Deployment의 Pod는 기본 설정에서 5분 넘게 기다린 뒤 다른 노드에 새로 만들어집니다. DaemonSet의 Pod는 다른 노드에 만들지 않습니다. 남은 두 노드에는 이미 하나씩 있기 때문입니다.
</details>

<details>
<summary>6. 매시 정각에 도는 CronJob이 Forbid이고, startingDeadlineSeconds는 없다. 1시에 시작한 작업이 2시 20분에 끝났다. 2시 몫은?</summary>

2시에는 건너뛰지만, 2시 20분에 이전 작업이 끝나면 놓친 2시 몫이 바로 시작될 수 있습니다. 이렇게 늦게 도는 것이 싫다면 `startingDeadlineSeconds: 600`처럼 허용할 시간을 정합니다.
</details>

## 참고 자료

강의 자료 「[기초편] 컨트롤러」(김태민, 인프런)를 바탕으로 했고, 아래 문서로 내용을 확인했습니다. (확인일: 2026-12-28)

[^lifecycle]: [Kubernetes – Pod Lifecycle](https://kubernetes.io/docs/concepts/workloads/pods/pod-lifecycle/)
[^healing]: [Kubernetes – Self-Healing](https://kubernetes.io/docs/concepts/architecture/self-healing/)
[^rs]: [Kubernetes – ReplicaSet](https://kubernetes.io/docs/concepts/workloads/controllers/replicaset/)
[^rc]: [Kubernetes – ReplicationController](https://kubernetes.io/docs/concepts/workloads/controllers/replicationcontroller/)
[^labels]: [Kubernetes – Labels and Selectors](https://kubernetes.io/docs/concepts/overview/working-with-objects/labels/)
[^deploy]: [Kubernetes – Deployments](https://kubernetes.io/docs/concepts/workloads/controllers/deployment/)
[^probe]: [Kubernetes – Liveness, Readiness, and Startup Probes](https://kubernetes.io/docs/concepts/workloads/pods/probes/)
[^bluegreen]: [Kubernetes Blog – Zero-downtime Deployment in Kubernetes with Jenkins](https://kubernetes.io/blog/2018/04/30/zero-downtime-deployment-kubernetes-jenkins/)
[^canary]: [Kubernetes – Deploy a Release Using a Canary Deployment](https://kubernetes.io/docs/tutorials/stateless-application/canary-deployment/)
[^ds]: [Kubernetes – DaemonSet](https://kubernetes.io/docs/concepts/workloads/controllers/daemonset/)
[^dsupdate]: [Kubernetes – Perform a Rolling Update on a DaemonSet](https://kubernetes.io/docs/tasks/manage-daemon/update-daemon-set/)
[^exporter]: [prometheus-community – prometheus-node-exporter Helm chart](https://github.com/prometheus-community/helm-charts/tree/main/charts/prometheus-node-exporter)
[^gluster]: [Kubernetes – Volume Types: glusterfs (removed)](https://kubernetes.io/docs/reference/storage/volume-types/#glusterfs)
[^good]: [Kubernetes Blog – Kubernetes Configuration Good Practices](https://kubernetes.io/blog/2025/11/25/configuration-good-practices/)
[^vip]: [Kubernetes – Virtual IPs and Service Proxies: External traffic policy](https://kubernetes.io/docs/reference/networking/virtual-ips/#external-traffic-policy)
[^srcip]: [Kubernetes – Create an External Load Balancer: Preserving the client source IP](https://kubernetes.io/docs/tasks/access-application-cluster/create-external-load-balancer/#preserving-the-client-source-ip)
[^job]: [Kubernetes – Jobs](https://kubernetes.io/docs/concepts/workloads/controllers/job/)
[^initimg]: [Docker Hub – tmkube/init](https://hub.docker.com/r/tmkube/init/tags)
[^cron]: [Kubernetes – CronJob](https://kubernetes.io/docs/concepts/workloads/controllers/cron-jobs/)
[^cronsrc]: [Kubernetes 소스 – cronjob_controllerv2.go](https://github.com/kubernetes/kubernetes/blob/master/pkg/controller/cronjob/cronjob_controllerv2.go)
[^deprecation]: [Kubernetes – Deprecated API Migration Guide: CronJob](https://kubernetes.io/docs/reference/using-api/deprecation-guide/#cronjob-v125)
[^cm]: [Kubernetes – ConfigMaps](https://kubernetes.io/docs/concepts/configuration/configmap/)
