# 4. Pod의 일생: 생명주기, Probe, QoS, 노드 스케줄링

> **한 줄 요약**: Pod가 `Running`이라고 서비스가 잘 되는 것은 아니다. **검사(Probe)** 로 앱의 상태를 알려 주고, **자원 설정(QoS)** 으로 부족할 때의 순서를 정하고, **스케줄링 규칙**으로 어느 노드에 놓을지 정한다.

[3장](3_Controllers_replicaset_deployment_daemonset_job.md)까지는 Pod를 만들고 개수를 유지하는 방법을 봤습니다. 이번에는 Pod 하나가 태어나서 끝날 때까지 무슨 일이 생기는지 따라갑니다. `➕ 보충` 표시는 강의 자료에 없거나 강의 이후 바뀌어 덧붙인 내용입니다. "설명용 숫자"는 이해를 돕기 위해 만든 것입니다.

## 한눈에 보기

| 순서 | 불편했던 점 | 나온 것 | 핵심 |
|:---:|---|---|---|
| 1 | Pod가 지금 어디까지 왔는지 모르겠다 | phase, conditions, 컨테이너 상태 | 요약부터 보고 자세한 상태로 내려간다 |
| 2 | `Running`인데 접속하면 오류가 난다 | readinessProbe | 준비된 Pod에만 요청을 보낸다 |
| 3 | 앱이 멈췄는데 프로세스는 살아 있다 | livenessProbe | 컨테이너를 다시 시작한다 |
| 4 | 노드 메모리가 부족하면 누가 먼저 꺼지나 | requests, limits와 QoS | 약속한 양보다 많이 쓰는 Pod가 먼저다 |
| 5 | GPU 노드에 아무 Pod나 올라간다 | affinity, taint와 toleration | Pod가 노드를 고르고, 노드가 Pod를 거절한다 |

---

## 1. Pod의 상태 읽기

### 큰 흐름: phase

**phase**는 Pod가 일생의 어디쯤 있는지 한 단어로 요약한 값입니다.[^lifecycle]

![Pending에서 Running을 거쳐 Succeeded 또는 Failed로 끝나는 흐름](images/04/01-phase.png)

| phase | 뜻 |
|---|---|
| `Pending` | 클러스터가 Pod를 받았지만 아직 컨테이너가 다 준비되지 않았다. 노드를 기다리는 시간과 이미지를 받는 시간도 포함된다 |
| `Running` | 노드에 배정됐고 컨테이너가 모두 만들어졌다. 하나 이상이 실행 중이거나 시작, 재시작하는 중이다 |
| `Succeeded` | 모든 컨테이너가 성공으로 끝났고 다시 시작하지 않는다 |
| `Failed` | 모든 컨테이너가 끝났고 하나 이상이 실패로 끝났다 |

강의 첫 그림은 Succeeded 다음에 Failed가 오는 것처럼 보이지만, 둘은 순서가 아니라 **둘 중 하나로 끝나는 결말**입니다. 웹 서버처럼 계속 도는 Pod는 보통 `Running`에 머물고, 끝이 있는 Job의 Pod가 `Succeeded`나 `Failed`로 끝납니다.

> ➕ **보충: `Unknown`은 거의 볼 일이 없습니다.** 강의에는 노드와 연락이 끊기면 `Unknown`이 된다고 나오고 공식 문서의 표에도 남아 있습니다. 하지만 쿠버네티스 소스에는 이 값에 "2015년부터 쓰지 않는다"는 사용 중단 표시가 있습니다.[^types] 지금은 노드가 죽으면 그 노드에 표시(taint)가 붙고, 기본 5분 뒤 Pod를 내보냅니다.[^taint] 자세한 것은 이 문서의 "4. 노드 스케줄링" 끝에서 봅니다.

### 자세한 상태: conditions와 컨테이너 상태

phase만으로는 "왜"를 알 수 없습니다. 그래서 `status` 안에 더 자세한 정보가 있습니다.

![Pod status 안의 phase, conditions, containerStatuses](images/04/02-status-layers.png)

**conditions**는 Pod가 통과한 관문입니다. 값은 `True`, `False`, `Unknown` 중 하나이고, `False`일 때는 `reason`에서 이유를 볼 수 있습니다.

![노드 배정부터 요청을 받기까지 통과하는 관문의 순서](images/04/03-startup-order.png)

| condition | `True`의 뜻[^lifecycle] |
|---|---|
| `PodScheduled` | 노드에 배정됐다 |
| `PodReadyToStartContainers` | 네트워크와 볼륨 준비가 끝났다. ➕ 강의 이후 추가됐고 1.37에서 정식 기능이 됐다 |
| `Initialized` | 초기화 컨테이너가 모두 성공했다 |
| `ContainersReady` | 모든 컨테이너가 준비됐다 |
| `Ready` | 요청을 받을 수 있다. Service가 이 값을 본다 |

그림은 초기화 컨테이너가 있는 Pod의 순서입니다. 초기화 컨테이너가 없으면 `Initialized`는 네트워크를 준비하기 전에 먼저 `True`가 됩니다.

**컨테이너 상태**는 컨테이너마다 따로 있습니다.

| 상태 | 뜻 | 자주 보는 `reason` |
|---|---|---|
| `Waiting` | 시작하려고 준비 중이다 | `ContainerCreating`, `CrashLoopBackOff` |
| `Running` | 실행 중이다 | - |
| `Terminated` | 실행이 끝났다 | `Completed`(성공), `Error`(실패), `OOMKilled`(메모리 초과) |

> **헷갈리기 쉬운 점**: `kubectl get pods`의 `STATUS` 칸은 phase가 아닙니다. 사람이 보기 쉽게 만든 값이라 `CrashLoopBackOff`, `Terminating`처럼 phase에 없는 말도 나옵니다.[^lifecycle]

### 초기화 컨테이너: 앱보다 먼저 할 일

앱을 켜기 전에 DB가 뜨기를 기다리거나 설정 파일을 만들어야 할 때가 있습니다. 이런 일을 **초기화 컨테이너(init container)** 에 맡깁니다.

- 적은 순서대로 하나씩 실행하고, 앞의 것이 성공해야 다음으로 넘어갑니다.
- 모두 성공해야 앱 컨테이너가 시작됩니다.
- 실패하면 성공할 때까지 다시 시도합니다. 단, `restartPolicy`가 `Never`이면 Pod 전체가 `Failed`가 됩니다.[^init]

> ➕ **보충: 사이드카 컨테이너.** 로그 수집기처럼 앱 옆에서 **계속 도는** 도우미는 `initContainers`에 넣고 그 컨테이너에 `restartPolicy: Always`를 적습니다. 앱보다 먼저 시작하고, 앱이 끝난 뒤에 종료됩니다. 1.33에서 정식 기능이 됐습니다.[^sidecar][^sidecargate]

### 컨테이너가 죽으면: restartPolicy

| 값 | 성공으로 끝남 (종료 코드 0) | 실패로 끝남 | 주로 쓰는 곳 |
|---|---|---|---|
| `Always` (기본값) | 다시 시작 | 다시 시작 | Deployment (이 값만 가능) |
| `OnFailure` | 그대로 둔다 | 다시 시작 | Job |
| `Never` | 그대로 둔다 | 그대로 둔다 | Job |

다시 시작해도 계속 죽으면 10초, 20초, 40초로 간격을 늘려 **최대 5분**까지 기다립니다. 이 대기 상태가 `CrashLoopBackOff`입니다. 10분 동안 문제없이 돌면 간격이 처음으로 돌아갑니다.[^lifecycle]

`CrashLoopBackOff`는 오류의 원인이 아니라 **"자꾸 죽어서 잠시 쉬는 중"** 이라는 뜻입니다. 원인은 로그에서 찾아야 합니다.

## 2. Probe: 앱의 상태를 물어보기

### 문제: Running인데 오류가 난다

`Running`은 컨테이너가 떴다는 뜻이지, 안의 앱이 준비됐다는 뜻이 아닙니다. 노드 하나가 죽어 Pod 2가 새로 떴다고 해 봅시다.

![부팅 중인 Pod로도 요청이 가서 오류가 나는 상황](images/04/04-without-probe.png)

문제는 두 번 생길 수 있습니다.

1. **켜지는 동안**: 앱이 부팅 중인데 요청이 들어온다 → **readinessProbe**
2. **운영하는 동안**: 프로세스는 살아 있지만 앱이 멈춰 계속 오류를 낸다 → **livenessProbe**

식당에 비유하면 readiness는 "지금 손님을 받아도 되나요?", liveness는 "주방이 멈췄으니 문을 닫았다 다시 열어야 하나요?"를 묻는 것입니다.

### readinessProbe: 준비된 Pod에만 요청 보내기

각 노드의 관리 프로그램인 **kubelet**이 정해진 간격으로 앱을 검사합니다.

![검사 결과에 따라 Service 대상에 넣고 빼는 흐름](images/04/05-readiness.png)

- 실패해도 **컨테이너를 끄지 않습니다.** 요청만 보내지 않습니다.
- 켜질 때뿐 아니라 **컨테이너가 도는 내내** 검사합니다. 운영 중에 실패해도 빠지고, 다시 성공하면 돌아옵니다.[^probe]
- 첫 검사가 끝나기 전에는 "준비 안 됨"으로 봅니다.

강의 예시는 노드의 폴더를 Pod에 연결하고, `ready.txt` 파일이 있는지 확인합니다.

```yaml
readinessProbe:
  exec:
    command: ["cat", "/readiness/ready.txt"]   # 파일이 있으면 성공(종료 코드 0)
  initialDelaySeconds: 5     # 컨테이너가 뜨고 5초 뒤부터
  periodSeconds: 10          # 10초마다
  successThreshold: 3        # 3번 연속 성공하면 준비 완료
```

파일이 없는 동안 Pod는 `Running`이지만 `Ready = False`입니다. 파일을 만들면 3번 연속 성공한 뒤 요청을 받기 시작합니다.

> ➕ **보충: Endpoints 대신 EndpointSlice.** Service가 요청을 보낼 Pod의 목록이 강의에서는 Endpoint입니다. 이 Endpoints API는 1.33에서 사용 중단(deprecated)됐고, 지금은 **EndpointSlice**를 봅니다.[^endpoints] 준비되지 않은 Pod는 목록에서 `ready: false`로 표시됩니다.[^eps]

### livenessProbe: 멈춘 앱 다시 켜기

메모리가 꽉 찼거나 서로 기다리다 멈춘(교착 상태) 앱은 프로세스가 살아 있어서 쿠버네티스가 알 수 없습니다. 이럴 때 직접 물어봅니다.

```yaml
livenessProbe:
  httpGet:
    path: /health
    port: 8080
  initialDelaySeconds: 5
  periodSeconds: 10
  failureThreshold: 3        # 3번 연속 실패하면 다시 시작
```

![세 번 연속 실패하면 컨테이너를 다시 시작하는 순서](images/04/06-liveness.png)

앱이 멈춘 뒤 다시 시작하기까지 대략 20~30초가 걸립니다(응답을 기다리는 시간은 뺀 계산). 다시 시작하는 것은 **Pod가 아니라 그 컨테이너**입니다. Pod는 같은 노드에 그대로 있습니다.

### 두 검사 비교

| | readinessProbe | livenessProbe |
|---|---|---|
| 묻는 것 | 지금 요청을 받을 수 있나 | 다시 켜야 하나 |
| 실패하면 | Service 대상에서 뺀다 | 컨테이너를 다시 시작한다 |
| `successThreshold` | 바꿀 수 있다 | 1만 된다 |
| 설정하지 않으면 | 컨테이너가 뜨면 바로 준비된 것으로 본다 | 프로세스가 스스로 종료될 때만 다시 시작한다 |

둘은 **서로 기다려 주지 않습니다.** readiness가 성공하지 않아도 liveness는 검사를 시작합니다.[^probe]

### 검사 방법과 설정값

| 방법 | 성공 기준[^probe] |
|---|---|
| `httpGet` | 응답 코드가 200 이상 400 미만 |
| `tcpSocket` | 포트가 열려 있다 |
| `exec` | 명령의 종료 코드가 0 |
| `grpc` (➕ 1.27에서 정식) | 응답 상태가 `SERVING` |

| 설정값 | 뜻 | 기본값 |
|---|---|:---:|
| `initialDelaySeconds` | 컨테이너가 뜬 뒤 첫 검사까지 기다리는 시간 | 0초 |
| `periodSeconds` | 검사 간격 | 10초 |
| `timeoutSeconds` | 응답을 기다리는 시간 | 1초 |
| `successThreshold` | 실패한 뒤 몇 번 연속 성공해야 성공으로 볼까 | 1회 |
| `failureThreshold` | 몇 번 연속 실패해야 실패로 볼까 | 3회 |

> **강의와 다른 점: `host`는 보통 적지 않습니다.** 강의에는 `httpGet`의 Host가 `localhost`로 나옵니다. 그런데 검사는 Pod 안이 아니라 노드의 kubelet이 보냅니다. 비워 두면 Pod의 IP로 가고, 공식 문서도 대부분의 경우 비워 두라고 합니다.[^probe]

### ➕ 보충: 늦게 켜지는 앱에는 startupProbe

**새로 생기는 고민**: 켜지는 데 2분이 걸리는 앱에 livenessProbe를 걸면, 켜지기도 전에 실패로 보고 다시 시작합니다. 영영 켜지지 못합니다.

`initialDelaySeconds`를 길게 잡을 수도 있지만, 켜지는 시간이 들쭉날쭉하면 맞추기 어렵습니다. 그래서 **부팅만 따로 검사하는 startupProbe**가 나왔습니다(1.20에서 정식).[^startupgate]

![startupProbe가 성공한 뒤에 나머지 검사를 시작하는 순서](images/04/07-startup-probe.png)

```yaml
startupProbe:
  httpGet: { path: /health, port: 8080 }
  periodSeconds: 10
  failureThreshold: 30       # 10초 × 30번 = 최대 5분까지 기다린다
```

일찍 켜지면 그 즉시 다음 단계로 넘어가므로, 넉넉히 잡아도 손해가 적습니다.

> ⚠️ **livenessProbe에서 DB를 확인하지 마세요.** DB가 잠깐 느려지면 모든 Pod가 함께 실패하고, 한꺼번에 재시작해 장애가 더 커집니다. liveness는 **앱 자신만** 확인합니다.[^spring] 쿠버네티스 문서도 livenessProbe를 잘못 만들면 장애가 번질 수 있다고 경고합니다.[^probe]

## 3. QoS: 자원이 부족하면 누가 먼저 꺼질까

### request와 limit 먼저

| | request | limit |
|---|---|---|
| 뜻 | 이만큼은 필요하다는 **예약** | 이 이상은 못 쓴다는 **상한** |
| 쓰이는 때 | 스케줄러가 노드를 고를 때 | 컨테이너가 실행 중일 때 |
| 넘으면 | 노드에 여유가 있으면 더 쓸 수 있다 | CPU는 **느려지고**, 메모리는 **강제 종료될 수 있다**[^resource] |

모두가 request보다 많이 쓰면 노드의 메모리가 모자랄 수 있습니다. 누군가는 꺼져야 합니다.

### 세 등급

쿠버네티스는 request와 limit을 보고 Pod마다 **QoS(Quality of Service) 등급**을 매깁니다. 따로 적는 설정이 아니라 **자동으로 정해지는 값**입니다.[^qos]

![requests와 limits로 QoS 등급을 정하는 순서](images/04/08-qos-decision.png)

| 등급 | 조건 | 어울리는 곳 |
|---|---|---|
| **Guaranteed** | **모든** 컨테이너에 CPU와 메모리의 request와 limit이 있고, 서로 같다 | 꺼지면 안 되는 DB, 핵심 API |
| **Burstable** | Guaranteed는 아니지만 뭔가 하나는 적었다 | 대부분의 앱 |
| **BestEffort** | 아무 컨테이너에도 CPU와 메모리 설정이 없다 | 꺼져도 되는 임시 작업 |

- **컨테이너가 여러 개면 모두 봅니다.** 하나라도 빠지면 Guaranteed가 아닙니다. 초기화 컨테이너도 포함됩니다.[^qossrc]
- limit만 적으면 request에 같은 값이 들어갑니다(다른 기본값이 없을 때).[^resource] 그래서 CPU와 메모리의 limit만 모두 적어도 Guaranteed가 됩니다.
- ➕ 컨테이너별이 아니라 Pod 전체에 한 번에 적는 방법(`spec.resources`)도 생겼습니다. 1.38에서 정식 기능이 됐고, 이때는 Pod에 적은 값으로 등급을 정합니다.[^podlevel]

### 실제로 꺼지는 순서

강의는 BestEffort → Burstable → Guaranteed 순서로 설명합니다. 대체로 맞지만, 메모리가 부족해지면 **서로 다른 두 가지 일**이 생길 수 있습니다.

| | 축출 (eviction) | OOM Kill |
|---|---|---|
| 누가 | kubelet | Linux 커널 |
| 언제 | 메모리가 기준(기본 100Mi)보다 적게 남았을 때 | 축출할 틈도 없이 메모리가 바닥났을 때 |
| 무엇을 | **Pod 전체**를 끝내고 `Failed`로 만든다 | **컨테이너의 프로세스**를 끝낸다 |
| 그다음 | Deployment 등이 새 Pod를 만든다 | `restartPolicy`에 따라 같은 Pod에서 다시 시작한다 |

**축출**은 QoS 등급을 직접 보지 않고, 아래 순서로 정합니다.[^eviction]

![request를 넘긴 Pod부터 우선순위와 초과량을 보고 내보내는 순서](images/04/09-eviction-order.png)

BestEffort는 request가 없으니 조금만 써도 "넘긴 것"이 되어 먼저 꺼집니다. 결과가 강의의 순서와 비슷해지는 이유입니다. 다만 **우선순위(PriorityClass)가 높으면 순서가 바뀔 수 있습니다.**

### Burstable끼리는: 강의의 OOM Score

OOM Kill에서는 점수가 가장 높은 컨테이너가 먼저 꺼집니다.

> **점수 ≈ 노드 메모리 중 사용한 비율(천분율) + 보정값**
> Burstable의 보정값 = 1000 − 1000 × (request ÷ 노드 메모리)[^eviction]

Guaranteed의 보정값은 −997, BestEffort는 1000이라 순서가 분명합니다. 강의의 예를 노드 메모리 16G(설명용 숫자)로 계산하면 이렇습니다.

| | 사용량 | request | 사용 비율 | 보정값 | 점수 |
|---|:---:|:---:|:---:|:---:|:---:|
| Pod 2 | 4G | 5G | 80% | 688 | 250 + 688 = **938** |
| Pod 3 | 4G | 8G | 50% | 500 | 250 + 500 = **750** |

Pod 2가 먼저 꺼진다는 결론은 강의와 같습니다. 두 가지만 바로잡습니다.

- 강의에는 Pod 2의 사용 비율이 75%로 적혀 있지만 4 ÷ 5는 **80%** 입니다.
- 비교하는 것은 "request의 몇 %를 썼나"가 아니라 **사용량에서 request를 뺀 값**에 가깝습니다. 축출의 마지막 비교도 뺄셈입니다.[^evictsrc]

<details>
<summary>두 계산의 결과가 달라지는 예 펼쳐 보기</summary>

같은 16G 노드입니다(설명용 숫자).

| | 사용량 | request | 사용 비율 | 사용량 − request | OOM 점수 |
|---|:---:|:---:|:---:|:---:|:---:|
| Pod X | 0.5G | 1G | 50% | −0.5G | 약 969 |
| Pod Y | 6G | 8G | 75% | −2G | 875 |

비율만 보면 Y가 먼저일 것 같지만, 점수는 **X가 더 높습니다.**

</details>

> **limit을 넘은 경우는 다릅니다.** 노드에 메모리가 남아 있어도, 컨테이너가 자기 메모리 limit을 넘으면 꺼질 수 있습니다. Guaranteed도 마찬가지입니다. 이때 상태에 `OOMKilled`와 종료 코드 137이 남습니다.[^oom]

## 4. 노드 스케줄링: Pod를 어디에 놓을까

### 스케줄러가 노드를 고르는 방법

**스케줄러**는 새 Pod를 놓을 노드를 두 단계로 고릅니다.[^scheduler]

![조건에 맞지 않는 노드를 거르고 점수로 고르는 두 단계](images/04/10-scheduler.png)

"자원이 부족한가"는 실제 사용량이 아니라 **이미 배정된 Pod들의 request 합계**로 따집니다. 노드가 한가해 보여도 request가 꽉 찼으면 배정되지 않습니다.[^resource]

보통은 맡겨 두면 됩니다. 직접 정해야 할 때 쓰는 방법은 세 갈래입니다.

| 하고 싶은 일 | 방법 | 예 |
|---|---|---|
| 노드를 고른다 | `nodeName`, `nodeSelector`, `nodeAffinity` | 한국에 있는 노드에만 |
| Pod끼리 모으거나 떨어뜨린다 | `podAffinity`, `podAntiAffinity` | 웹과 서버는 같은 곳에, 복제본은 다른 곳에 |
| 노드가 Pod를 거절한다 | taint와 toleration | GPU 노드는 GPU 작업만 |

### 노드 고르기

| 방법 | 고르는 기준 | 맞는 노드가 없으면 |
|---|---|---|
| `nodeName` | 노드 이름. **스케줄러를 거치지 않는다** | 실행되지 않는다. 자원이 부족하면 `Failed`가 된다 |
| `nodeSelector` | 라벨의 키와 값이 모두 같아야 한다 | `Pending`으로 기다린다 |
| `nodeAffinity` | 키만 비교하거나 여러 값 중 하나를 고를 수도 있다 | 필수(required)면 기다리고, 선호(preferred)면 다른 노드로 간다 |

`nodeName`은 스케줄러의 자원 확인을 건너뛰고, 노드 이름도 바뀔 수 있어, 특별한 경우가 아니면 쓰지 않습니다.[^assign]

**필수와 선호의 차이**: `ch` 라벨이 붙은 노드를 찾는데 그런 노드가 없다면 이렇게 됩니다.

![required는 기다리고 preferred는 다른 노드로 가는 비교](images/04/11-required-preferred.png)

```yaml
affinity:
  nodeAffinity:
    requiredDuringSchedulingIgnoredDuringExecution:     # 필수
      nodeSelectorTerms:
      - matchExpressions:
        - { key: kr, operator: Exists }                 # kr 라벨이 있기만 하면 된다
    preferredDuringSchedulingIgnoredDuringExecution:    # 선호
    - weight: 50                                        # 1~100. 클수록 더 원한다
      preference:
        matchExpressions:
        - { key: kr, operator: In, values: ["az-1"] }
```

이름이 길지만 뜻은 단순합니다. **스케줄링할 때는 따지고(DuringScheduling), 실행 중에는 무시한다(IgnoredDuringExecution)** 는 말입니다. 배정된 뒤 노드의 라벨이 바뀌어도 Pod는 계속 돕니다.[^assign]

<details>
<summary>operator 여섯 가지 펼쳐 보기</summary>

노드 1은 `A=1`, 노드 2는 `A=2`, 노드 3은 `A=3`일 때입니다. `Exists`와 `DoesNotExist` 줄만 노드 3에 `A`가 없고 `B=2`가 있다고 봅니다.

| operator | 조건 | 고르는 노드 |
|---|---|---|
| `Exists` | 키 A가 있다 | 1, 2 |
| `DoesNotExist` | 키 A가 없다 | 3 |
| `In` | A가 2, 3 중 하나 | 2, 3 |
| `NotIn` | A가 2, 3이 아니다 | 1 |
| `Gt` | A가 2보다 크다 | 3 |
| `Lt` | A가 2보다 작다 | 1 |

- ➕ `NotIn`은 **키 A가 아예 없는 노드도 고릅니다.**[^labels]
- `Gt`와 `Lt`는 정수만 되고, `podAffinity`에서는 쓸 수 없습니다.[^assign]

</details>

**가중치(weight)**: 선호 조건이 여럿이면 맞는 조건의 weight를 더해 점수에 반영합니다. 강의의 예입니다.

| | 자원 점수 | 맞는 선호 조건 | 합계 |
|---|:---:|:---:|:---:|
| 노드 1 (`us`) | 50 | +10 | 60 |
| 노드 2 (`kr`) | 30 | +50 | **80** → 선택 |

> ➕ **보충**: 표는 원리를 보여 주는 단순한 계산입니다. 실제로는 노드마다 더한 weight를 0~100점으로 맞춘 뒤, 자원 등 다른 항목의 점수와 합칩니다.[^nodeaffsrc] 그래서 **weight는 선호 조건끼리의 상대적인 크기**로 보면 됩니다. weight가 50이라고 총점에 꼭 50점이 더해지지는 않습니다.

### Pod끼리 모으기: podAffinity

웹과 서버가 **같은 노드의 디스크**를 함께 써야 한다면 둘은 같은 노드에 있어야 합니다. 이때 노드가 아니라 **이미 떠 있는 Pod의 라벨**을 기준으로 고릅니다.

![web Pod가 있는 구역으로 server Pod를 배정하는 그림](images/04/12-pod-affinity.png)

`topologyKey`는 **"같은 곳"의 범위**를 정하는 노드 라벨의 키입니다. 값이 같은 노드들을 한 구역으로 봅니다.

| `topologyKey` | "같은 곳"의 뜻 |
|---|---|
| `kubernetes.io/hostname` | 같은 노드 |
| `topology.kubernetes.io/zone` | 같은 영역(가용 영역) |
| `a-team` (강의 예) | `a-team` 값이 같은 노드들 |

web Pod가 아직 어디에도 없으면 server Pod는 `Pending`으로 기다립니다(필수 조건일 때).

> ➕ **보충**: 강의는 `hostPath`를 쓰는 PV 때문에 podAffinity가 필요하다고 설명합니다. 지금은 노드의 디스크를 쓸 때 `local` 볼륨을 권합니다. PV에 노드를 적어 두면 스케줄러가 그 노드로 Pod를 보내 줍니다.[^local] PV는 [5장](5_Objects_headless_service_storage_auth_dashboard.md)에서 다룹니다.

### Pod끼리 떨어뜨리기: podAntiAffinity

원본(master)과 복제본(slave)이 같은 노드에 있으면, 노드 하나가 죽을 때 둘 다 잃습니다. 그래서 서로 다른 곳에 둡니다.

![master Pod가 없는 구역으로 slave Pod를 배정하는 그림](images/04/13-pod-anti-affinity.png)

```yaml
affinity:
  podAntiAffinity:
    requiredDuringSchedulingIgnoredDuringExecution:
    - topologyKey: kubernetes.io/hostname    # 같은 노드를 피한다
      labelSelector:
        matchLabels: { type: master }        # 이 라벨의 Pod가 있는 곳은 제외
```

> ➕ **보충: 고르게 나누려면 `topologySpreadConstraints`.** 필수 podAntiAffinity로 복제본끼리 떨어뜨리면 한 구역에 **하나만** 놓을 수 있습니다. 노드가 3대인데 Pod가 4개면 하나는 `Pending`입니다. "구역마다 개수 차이를 1개까지만"처럼 고르게 나누려면 이쪽을 씁니다.[^spread] 또 Pod 사이의 affinity는 계산이 많아 노드가 수백 대를 넘는 클러스터에는 권하지 않습니다.[^assign]

### 노드가 거절하기: taint와 toleration

affinity는 Pod가 노드를 고르는 것이라, 아무 설정이 없는 Pod가 비싼 GPU 노드에 올라가는 것은 막지 못합니다. 그래서 **노드 쪽에 출입 제한(taint)** 을 걸고, 허락받은 Pod에만 **출입증(toleration)** 을 줍니다.

![GPU 노드가 toleration 없는 Pod를 거절하는 그림](images/04/14-taint.png)

```bash
kubectl taint nodes node1 hw=gpu:NoSchedule     # 제한 걸기
kubectl taint nodes node1 hw=gpu:NoSchedule-    # 풀기 (끝에 - 를 붙인다)
kubectl label nodes node1 gpu=no1               # nodeSelector로 고를 수 있게 라벨도 붙인다
```

```yaml
spec:
  tolerations:                # 출입증: GPU 노드에 들어갈 수 있다
  - key: hw
    operator: Equal           # Exists로 쓰면 값은 보지 않는다
    value: gpu
    effect: NoSchedule
  nodeSelector:               # 목적지: GPU 노드로 간다
    gpu: no1
```

> **가장 많이 하는 실수**: toleration은 "들어갈 수 있다"일 뿐 **"그곳으로 간다"가 아닙니다.** toleration만 있으면 일반 노드로 갈 수도 있습니다. GPU 노드로 보내려면 `nodeSelector`나 `nodeAffinity`를 함께 적습니다.[^taint]

**effect 세 가지**

| effect | 새 Pod | 이미 도는 Pod |
|---|---|---|
| `NoSchedule` | 배정하지 않는다 | 그대로 둔다 |
| `PreferNoSchedule` | 되도록 피하지만, 다른 곳이 없으면 배정할 수 있다 | 그대로 둔다 |
| `NoExecute` | 배정하지 않는다 | **내보낸다** |

`NoExecute`가 붙으면 이미 돌던 Pod는 세 갈래로 나뉩니다.

![NoExecute taint가 붙었을 때 Pod가 나가거나 남는 세 경우](images/04/15-noexecute.png)

```yaml
tolerations:
- operator: Exists            # key를 비우면 모든 taint에 맞는다. 이때는 Exists만 된다
  effect: NoExecute
  tolerationSeconds: 60       # 60초 뒤에 나간다
```

> **강의와 다른 점: `nodeName`은 NoSchedule에 막히지 않습니다.** 강의 그림에는 노드를 직접 지정한 Pod도 taint가 있는 노드에 못 들어간다고 나옵니다. 실제로는 `nodeName`을 쓰면 스케줄러를 거치지 않으므로 `NoSchedule`이 있어도 배정됩니다. 막히는 것은 `NoExecute`일 때입니다.[^taint]

**쿠버네티스가 스스로 붙이는 taint**도 있습니다.

| 상황 | taint | 결과 |
|---|---|---|
| 노드가 죽거나 연락이 끊겼다 | `node.kubernetes.io/not-ready`, `unreachable` (`NoExecute`) | 따로 정하지 않은 Pod에는 300초 toleration이 자동으로 들어가 있어, **5분 뒤** 내보낸다[^taint] |
| 노드 메모리가 부족하다 | `node.kubernetes.io/memory-pressure` (`NoSchedule`) | 새 BestEffort Pod를 받지 않는다[^taint] |
| 컨트롤 플레인 노드다 | `node-role.kubernetes.io/control-plane` (`NoSchedule`) | kubeadm이 붙인다. 일반 Pod가 올라가지 않는다[^cptaint] |

## 5. 한 번에 보는 YAML

앞에서 배운 것을 Deployment 하나에 모았습니다. 이미지는 쿠버네티스 공식 문서의 Probe 예제에 쓰인 테스트용 서버입니다.[^probe]

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
spec:
  replicas: 2
  selector:
    matchLabels:
      app: web
  template:
    metadata:
      labels:
        app: web
    spec:
      topologySpreadConstraints:             # 노드마다 고르게 나눈다
      - maxSkew: 1                           # 개수 차이는 1개까지
        topologyKey: kubernetes.io/hostname
        whenUnsatisfiable: ScheduleAnyway    # 안 되면 그냥 배정한다
        labelSelector:
          matchLabels:
            app: web
      containers:
      - name: app
        image: registry.k8s.io/e2e-test-images/agnhost:2.66.1
        args: ["netexec", "--http-port=8080"]
        ports:
        - containerPort: 8080
        resources:                           # CPU limit이 없으니 Burstable
          requests:
            cpu: 100m
            memory: 128Mi
          limits:
            memory: 256Mi
        startupProbe:                        # 부팅: 최대 5분 기다린다
          httpGet:
            path: /healthz
            port: 8080
          periodSeconds: 10
          failureThreshold: 30
        readinessProbe:                      # 요청을 받을 수 있나
          httpGet:
            path: /readyz
            port: 8080
          periodSeconds: 5
        livenessProbe:                       # 다시 켜야 하나
          httpGet:
            path: /healthz
            port: 8080
          periodSeconds: 10
          failureThreshold: 3
```

## 6. 실무에서 자주 겪는 문제

먼저 `kubectl get pods`로 상태를 보고, `kubectl describe pod <이름>`의 맨 아래 **Events**를 읽습니다. 대부분의 이유가 여기에 있습니다.

| 보이는 상태 | 의심할 것 | 확인 |
|---|---|---|
| `Pending`이 계속된다 | request가 너무 크다, 라벨이나 taint 조건에 맞는 노드가 없다 | Events의 `FailedScheduling` 메시지 |
| `Init:0/2`에서 멈췄다 | 첫 번째 초기화 컨테이너가 끝나지 않았다 | `kubectl logs <Pod> -c <초기화 컨테이너>` |
| `ImagePullBackOff` | 이미지 이름이 틀렸거나 받을 권한이 없다 | Events의 이미지 관련 메시지 |
| `CrashLoopBackOff` | 앱이 켜지다 죽는다, livenessProbe가 너무 급하다 | `kubectl logs <Pod> --previous` |
| `Running`인데 `READY 0/1` | readinessProbe가 실패한다 | Events의 `Readiness probe failed` |
| `RESTARTS`가 계속 는다 | liveness 실패 또는 메모리 limit 초과 | `describe`의 `Last State`가 `OOMKilled`인가 |

자주 쓰는 명령입니다.

```bash
# 죽기 전 컨테이너의 로그 (재시작한 뒤에는 이것이 중요하다)
kubectl logs web-abc --previous

# QoS 등급 확인
kubectl get pod web-abc -o jsonpath='{.status.qosClass}'

# Service가 요청을 보내는 Pod 목록 확인
kubectl get endpointslices -l kubernetes.io/service-name=web

# 노드의 라벨과 taint 확인
kubectl get nodes --show-labels
kubectl describe node node1
```

---

## 완성된 그림

![배정, 부팅, 요청 처리, 재시작과 축출을 이은 Pod의 일생](images/04/16-overview.png)

문제가 생겼을 때 되돌아가는 곳이 서로 다릅니다. **livenessProbe 실패는 같은 Pod 안에서 컨테이너만** 다시 켜고, **축출은 Pod 자체를 끝냅니다.** 축출된 Pod를 대신할 새 Pod는 Deployment 같은 컨트롤러가 만들고, 스케줄러가 노드부터 다시 고릅니다.

## 복습 질문

먼저 답해 보고 펼쳐 보세요.

<details>
<summary>1. 배포했더니 새 Pod가 Running인데 READY는 0/1이다. 사용자의 요청은 어디로 갈까?</summary>

준비된 다른 Pod로만 갑니다. readinessProbe가 실패하는 Pod는 `Ready = False`라서 Service 대상에서 빠집니다. Rolling Update라면 새 Pod가 준비될 때까지 배포도 더 나아가지 않습니다. 컨테이너는 다시 시작되지 않으므로 Events와 로그에서 이유를 찾아야 합니다.
</details>

<details>
<summary>2. 켜지는 데 2분 걸리는 앱에 livenessProbe를 기본값으로 걸었더니 계속 재시작한다. 왜 그렇고, 어떻게 고칠까?</summary>

기본값은 10초 간격에 3번 실패라서, 켜지기 전에 실패로 판단해 다시 시작합니다. startupProbe를 추가해 부팅 시간을 넉넉히 줍니다. 예를 들어 10초 간격에 `failureThreshold: 30`이면 최대 5분을 기다립니다.
</details>

<details>
<summary>3. 컨테이너가 두 개인 Pod에서 앱에는 CPU와 메모리의 request와 limit을 같게 적었고, 로그 수집기에는 아무것도 적지 않았다. QoS 등급은?</summary>

Burstable입니다. Guaranteed가 되려면 **모든** 컨테이너가 조건을 만족해야 합니다. 뭔가 하나는 적었으니 BestEffort도 아닙니다.
</details>

<details>
<summary>4. GPU 작업 Pod에 toleration을 적었는데 일반 노드에 배정됐다. 무엇이 빠졌을까?</summary>

`nodeSelector`나 `nodeAffinity`입니다. toleration은 taint가 있는 노드에 들어갈 수 있게 해 줄 뿐, 그 노드로 보내지는 않습니다. 노드에 라벨을 붙이고 그 라벨을 고르게 합니다.
</details>

<details>
<summary>5. 노드에 NoExecute taint를 붙였더니 어떤 Pod는 바로 나가고, 어떤 Pod는 나중에 나가고, 어떤 Pod는 남았다. 차이는?</summary>

바로 나간 Pod는 맞는 toleration이 없습니다. 나중에 나간 Pod는 toleration에 `tolerationSeconds`가 있어 그 시간만큼 버텼습니다. 남은 Pod는 시간 제한이 없는 toleration을 가지고 있습니다.
</details>

<details>
<summary>6. 노드 메모리가 부족해졌다. request가 1Gi인데 1.5Gi를 쓰는 Pod A와, request가 4Gi인데 3Gi를 쓰는 Pod B 중 누가 먼저 축출될까?</summary>

Pod A입니다. 사용량은 B가 더 많지만, 축출에서는 **request를 넘겼는지**를 가장 먼저 봅니다. A는 넘겼고 B는 넘기지 않았습니다.
</details>

## 참고 자료

강의 자료 「[중급편] Pod」(김태민, 인프런)를 바탕으로 했고, 아래 문서로 내용을 확인했습니다. (확인일: 2026-12-28, 쿠버네티스 1.38 문서 기준)

[^lifecycle]: [Kubernetes – Pod Lifecycle](https://kubernetes.io/docs/concepts/workloads/pods/pod-lifecycle/)
[^types]: [Kubernetes API 소스 – PodPhase의 PodUnknown 설명](https://github.com/kubernetes/kubernetes/blob/master/staging/src/k8s.io/api/core/v1/types.go)
[^init]: [Kubernetes – Init Containers](https://kubernetes.io/docs/concepts/workloads/pods/init-containers/)
[^sidecar]: [Kubernetes – Sidecar Containers](https://kubernetes.io/docs/concepts/workloads/pods/sidecar-containers/)
[^sidecargate]: [Kubernetes – Feature Gates: SidecarContainers](https://kubernetes.io/docs/reference/command-line-tools-reference/feature-gates/#SidecarContainers)
[^probe]: [Kubernetes – Liveness, Readiness, and Startup Probes](https://kubernetes.io/docs/concepts/workloads/pods/probes/)
[^startupgate]: [Kubernetes – Feature Gates (removed): StartupProbe](https://kubernetes.io/docs/reference/command-line-tools-reference/feature-gates-removed/)
[^endpoints]: [Kubernetes Blog – v1.33: Continuing the transition from Endpoints to EndpointSlices](https://kubernetes.io/blog/2025/04/24/endpoints-deprecation/)
[^eps]: [Kubernetes – EndpointSlices: Conditions](https://kubernetes.io/docs/concepts/services-networking/endpoint-slices/#conditions)
[^spring]: [Spring Boot – Checking External State With Kubernetes Probes](https://docs.spring.io/spring-boot/reference/actuator/endpoints.html#actuator.endpoints.kubernetes-probes.external-state)
[^resource]: [Kubernetes – Resource Management for Pods and Containers](https://kubernetes.io/docs/concepts/configuration/manage-resources-containers/)
[^qos]: [Kubernetes – Pod Quality of Service Classes](https://kubernetes.io/docs/concepts/workloads/pods/pod-qos/)
[^qossrc]: [Kubernetes 소스 – ComputePodQOS](https://github.com/kubernetes/kubernetes/blob/master/pkg/apis/core/v1/helper/qos/qos.go)
[^podlevel]: [Kubernetes – Feature Gates: PodLevelResources](https://kubernetes.io/docs/reference/command-line-tools-reference/feature-gates/#PodLevelResources)
[^eviction]: [Kubernetes – Node-pressure Eviction](https://kubernetes.io/docs/concepts/scheduling-eviction/node-pressure-eviction/)
[^evictsrc]: [Kubernetes 소스 – kubelet eviction helpers (rankMemoryPressure)](https://github.com/kubernetes/kubernetes/blob/master/pkg/kubelet/eviction/helpers.go)
[^oom]: [Kubernetes – Assign Memory Resources to Containers and Pods](https://kubernetes.io/docs/tasks/configure-pod-container/assign-memory-resource/)
[^scheduler]: [Kubernetes – Kubernetes Scheduler](https://kubernetes.io/docs/concepts/scheduling-eviction/kube-scheduler/)
[^assign]: [Kubernetes – Assigning Pods to Nodes](https://kubernetes.io/docs/concepts/scheduling-eviction/assign-pod-node/)
[^labels]: [Kubernetes – Labels and Selectors](https://kubernetes.io/docs/concepts/overview/working-with-objects/labels/)
[^nodeaffsrc]: [Kubernetes 소스 – NodeAffinity 플러그인 (Score, NormalizeScore)](https://github.com/kubernetes/kubernetes/blob/master/pkg/scheduler/framework/plugins/nodeaffinity/node_affinity.go)
[^local]: [Kubernetes – Volume types: local](https://kubernetes.io/docs/reference/storage/volume-types/#local)
[^spread]: [Kubernetes – Pod Topology Spread Constraints](https://kubernetes.io/docs/concepts/scheduling-eviction/topology-spread-constraints/)
[^taint]: [Kubernetes – Taints and Tolerations](https://kubernetes.io/docs/concepts/scheduling-eviction/taint-and-toleration/)
[^cptaint]: [Kubernetes – Well-Known Labels, Annotations and Taints](https://kubernetes.io/docs/reference/labels-annotations-taints/#node-role-kubernetes-io-control-plane-taint)
