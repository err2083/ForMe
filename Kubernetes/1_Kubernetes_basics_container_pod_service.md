# 1. 쿠버네티스 기초 다지기 (Getting Started)

> **한 줄 요약**: 컨테이너를 여러 서버에서 돌리면 사람이 할 일이 너무 많아진다. 쿠버네티스는 **"이 상태로 유지해 줘"라고 적어 두면 그 상태를 계속 맞춰 주는 관리자**다.

용어를 외우기보다 **"무엇이 불편해서 이게 나왔나"** 를 따라가면 됩니다. `➕ 보충` 표시는 강의 자료에 없어 덧붙인 내용입니다. 기술 내용은 공식 문서로 확인했고, 비유와 "설명용 숫자"는 이해를 돕기 위해 만든 것입니다.

## 한눈에 보기

| 순서 | 불편했던 점 | 나온 것 | 핵심 |
|:---:|---|---|---|
| 1 | 서비스마다 여유 서버를 따로 두고, 장애와 배포를 손으로 처리한다 | 쿠버네티스 | 서버를 한데 묶고 운영을 자동화한다 |
| 2 | VM은 서비스마다 OS가 통째로 필요하다 | 컨테이너 | OS 커널을 함께 쓰고 프로세스만 격리한다 |
| 3 | 일부 기능만 바빠도 VM 전체를 늘려야 한다 | Pod | 필요한 부분만 골라 늘린다 |
| 4 | 직접 띄워 보자 | Docker → Pod → Service | 이미지를 만들고, 띄우고, 연결한다 |
| 5 | Pod를 하나씩 손으로 관리할 수 없다 | 컨트롤러 | 개수 유지와 버전 교체를 맡긴다 |

---

## 1. 쿠버네티스가 왜 필요할까

### 서버가 낭비된다

서비스 A는 아침, B는 낮, C는 밤에 바쁩니다. 바쁠 때는 3대, 한가할 때는 1대가 필요하다고 해 봅시다(설명용 숫자).

**이전**: 서비스마다 전용 서버를 둡니다. 가장 바쁠 때에 맞춰 3대, 장애에 대비한 예비 서버 1대씩입니다.

![서비스마다 전용 서버와 예비 서버를 따로 둔 구조](images/01/01-dedicated-servers.png)

모두 **12대**입니다. 아침에 B와 C의 서버가 놀고 있어도 A가 빌려 쓸 수 없습니다.

**쿠버네티스**: 서버를 한데 묶고, 그때그때 바쁜 서비스에 자리를 내줍니다.

![여러 서비스가 서버를 함께 쓰는 구조](images/01/02-shared-pool.png)

어느 시간대든 3 + 1 + 1 = 5대면 되고, 예비 2대를 함께 써도 **7대**입니다. 바쁜 시간이 서로 다를수록 효과가 큽니다.

### 사람이 하던 일을 대신한다

| 상황 | 이전 | 쿠버네티스 |
|---|---|---|
| 접속자가 몰린다 | 사람이 서버를 추가한다 | **오토 스케일링**: 설정한 기준에 따라 Pod 수를 조절한다 |
| 서버가 죽는다 | 예비 서버로 사람이 옮긴다 | **오토 힐링**: 다른 서버에 새 Pod를 만든다[^heal] |
| 새 버전을 배포한다 | 서버마다 차례로 교체한다 | **Deployment**: 새 버전으로 조금씩 바꾼다 |

오토 스케일링은 저절로 켜지지 않습니다. "평균 CPU 50% 유지" 같은 규칙(HorizontalPodAutoscaler, HPA)을 따로 만들어야 하고, CPU 사용량을 알려 주는 Metrics Server도 보통 따로 설치합니다.[^hpa]

### 이 모든 것의 원리: 원하는 상태를 적어 둔다

우리는 "Pod를 3개로 유지해 줘"라고 적기만 합니다. 쿠버네티스는 **실제 상태를 계속 확인하고, 다르면 맞춥니다.** 온도 조절기에 24도를 설정해 두면 알아서 켜지고 꺼지는 것과 비슷합니다.[^controller]

![원하는 상태와 실제 상태를 비교해 맞추는 반복 과정](images/01/03-desired-state.png)

> ➕ **보충: 오토 힐링은 '이사'가 아니라 '새로 만들기'입니다.**
> - 죽은 Pod가 다른 서버로 옮겨 가는 것이 아닙니다. 새 Pod가 대신 만들어집니다.[^lifecycle]
> - 서버(노드)가 응답하지 않아도 바로 바꾸지 않습니다. 기본 설정에서는 50초 동안 응답이 없으면 이상으로 표시하고[^kcm], 거기서 **5분을 더** 기다린 뒤 Pod를 내보냅니다.[^node]

### 배포 방식 세 가지

v1 3개를 v2로 바꾸는 경우입니다.

| 방식 | 바꾸는 과정 | 장점 | 단점 |
|---|---|---|---|
| **Rolling Update** | 새 Pod를 띄우고 옛 Pod를 지우기를 반복한다 | 환경을 두 벌 두지 않아도 된다 | 잠시 두 버전이 함께 응답하고, 되돌리기도 차례로 한다 |
| **Blue-Green** | v2 3개를 모두 띄운 뒤 접속을 한 번에 v2로 돌린다 | 접속만 되돌리면 바로 복구된다 | 똑같은 환경이 두 벌 필요하다 |
| **Canary** | `v1 v1 v2`처럼 일부만 v2로 두고 지켜본다 | 문제가 생겨도 일부 사용자만 겪는다 | 지켜보고 판단하는 과정이 필요하다 |

방식별 특징은 HashiCorp의 비교 문서로 확인했습니다.[^strategy] Deployment로 Pod 3개를 Rolling Update 하면 이렇게 진행됩니다. 기본 설정에서는 **3개 이상을 늘 유지하고, 잠시 4개까지 늘어납니다.**[^deploy]

![Pod를 하나씩 v1에서 v2로 바꾸는 순서](images/01/04-rolling-update.png)

> ➕ **보충**: 강의 그림은 셋 다 Deployment 아래에 적었지만, Deployment에 **설정값으로 들어 있는 방식은 `RollingUpdate`(기본값)와 `Recreate`(모두 끄고 새로 띄움)** 입니다.[^deploy] Blue-Green과 Canary는 보통 Deployment를 두 개 만들어 구현합니다. Blue-Green은 Service가 가리키는 쪽을 바꾸고[^bluegreen], Canary는 두 버전의 Pod 개수로 비율을 조절합니다.[^canary]

## 2. VM과 컨테이너는 무엇이 다를까

![VM과 컨테이너의 계층 비교](images/01/05-vm-vs-container.png)

아래에서 위로 쌓인 모습입니다. **게스트 OS가 있느냐 없느냐**가 가장 큰 차이입니다.

| | VM | 컨테이너 |
|---|---|---|
| 비유 | 단독 주택. 수도와 전기가 집마다 따로 | 아파트. 수도와 전기는 함께, 집 안은 따로 |
| OS | VM마다 게스트 OS가 있다 | 호스트의 커널을 함께 쓴다 |
| 시작 | OS부터 켜야 해서 느리다 | 켤 OS가 없어서 빠르다 |
| 다른 OS | Windows 위에 Linux VM도 된다 | Linux 컨테이너에는 Linux 커널이 필요하다 |
| 보안 | 격리가 더 강하다 | 커널이 뚫리면 같은 서버의 다른 컨테이너도 위험하다 |

표의 차이는 Docker 공식 문서[^dockervm]와 NIST(미국 국립표준기술연구소)의 컨테이너 보안 가이드[^nist]로 확인했습니다. Mac에서도 Linux 컨테이너를 돌릴 수 있는 것은 Docker Desktop이 **Linux VM**을 띄우고 그 안에서 실행하기 때문입니다.[^vmm]

### 컨테이너는 어떻게 격리될까

컨테이너는 작은 컴퓨터가 아니라 **격리된 프로세스**입니다. Linux 커널의 기능 두 가지를 씁니다.

![namespace와 cgroups로 프로세스를 격리한 컨테이너](images/01/06-namespace-cgroups.png)

| 기능 | 하는 일 | 예 |
|---|---|---|
| **namespace** | 무엇이 **보이는지** 나눈다 | 다른 컨테이너의 프로세스와 파일이 보이지 않는다 |
| **cgroups** | 얼마나 **쓰는지** 제한한다[^cgroups] | 메모리는 512MB까지, CPU는 1개까지 |

<details>
<summary>강의에 나온 namespace 종류 펼쳐 보기</summary>

| 이름 | 나누는 것[^ns] |
|---|---|
| `mnt` | 마운트 지점 (보이는 파일 시스템) |
| `pid` | 프로세스 번호 |
| `net` | 네트워크 장치, IP, 포트 |
| `ipc` | 프로세스끼리 주고받는 통신 자원 |
| `uts` | 호스트 이름 |
| `user` | 사용자와 그룹 번호 |

강의에는 cgroups가 네트워크도 제한한다고 나옵니다. 정확히는 cgroups(v1의 `net_cls`)가 네트워크 패킷에 **꼬리표를 붙이고**, 속도 제한은 그 꼬리표를 본 `tc` 같은 다른 도구가 합니다.[^cgroups]

</details>

### 이미지: 실행 환경까지 함께 옮기기

**문제**: Linux 6 서버에서 OpenJDK 1.6으로 돌던 서비스를 Linux 7 서버로 옮기면, 자바 버전이나 라이브러리가 달라 실행되지 않을 수 있습니다.
**해결**: 프로그램과 필요한 라이브러리를 **이미지** 하나에 담습니다. 새 서버에는 컨테이너 런타임만 있으면 됩니다.

![이미지로 묶어 다른 서버로 옮기는 흐름](images/01/07-image-portability.png)

서비스마다 버전이 달라도 한 서버에서 충돌 없이 돌아갑니다.

> ➕ **보충: 이미지에 커널은 없습니다.** 그래서 어디서나 반드시 돌아가는 것은 아닙니다. 예를 들어 CentOS 6처럼 오래된 이미지는 옛 커널 기능(vsyscall)을 쓰는데, 이 기능을 끈 새 커널에서는 비정상 종료된 사례가 있습니다.[^vsyscall]

> ➕ **보충: 강의 이후 바뀐 런타임.** 강의(2019)에 나온 rkt는 개발이 끝났습니다.[^rkt] 쿠버네티스는 1.24부터 Docker Engine 직접 지원(dockershim)을 뺐고, 지금은 containerd, CRI-O 같은 런타임을 씁니다.[^runtime] **Docker로 만든 이미지는 그대로 쓸 수 있습니다.**[^dockershim]

## 3. 필요한 부분만 늘리기: Pod

한 서비스가 모듈 A, B, C로 이루어져 있고 **C만 바쁘다**고 해 봅시다.

![VM은 통째로, Pod는 필요한 것만 늘리는 비교](images/01/08-pod-scaling.png)

**Pod**는 쿠버네티스가 만들고 관리하는 **가장 작은 단위**입니다. 컨테이너를 한 개 이상 담고, 같은 Pod의 컨테이너는 IP와 포트를 함께 씁니다.[^pod]

**한 Pod에 넣을지, 나눌지**는 이렇게 판단합니다.

- 자원을 나눠 쓰며 **꼭 붙어서** 일해야 한다 → 한 Pod에 넣는다. 예) 앱과 그 앱의 로그를 보내는 도우미
- 따로 늘리고 싶다 → Pod를 나눈다. 늘리는 단위가 Pod라서, 한 Pod에 넣으면 함께 늘어난다

가장 흔한 방식은 **Pod 하나에 컨테이너 하나**입니다.[^pod] C만 늘리려면 C가 따로 실행할 수 있는 프로그램으로 나뉘어 있어야 합니다. 한 덩어리로 짠 앱을 그대로 올리면 여전히 통째로 늘어납니다.

## 4. Hello World를 세 가지 방법으로 띄우기

같은 프로그램(`hello.js`, 8000번 포트)을 세 환경에서 실행합니다. 갈수록 앞에 한 겹씩 더 붙습니다.

![Linux, Docker, 쿠버네티스에서 요청이 지나는 포트](images/01/09-hello-ports.png)

### ① Linux에서 바로 실행

```bash
node hello.js     # 서버에 Node.js가 설치돼 있어야 한다
```

### ② Docker로 실행

`Dockerfile`은 이미지를 만드는 순서를 적은 파일입니다.

```dockerfile
# Node.js가 들어 있는 이미지에서 시작
FROM node:slim
# 8000번을 쓴다는 표시
EXPOSE 8000
# 프로그램 복사
COPY hello.js .
# 컨테이너가 뜰 때 실행할 명령
CMD node hello.js
```

```bash
docker build -t tmkube/hello .             # 이미지 만들기
docker run -d -p 8100:8000 tmkube/hello    # 호스트 8100 → 컨테이너 8000
docker push tmkube/hello                   # Docker Hub에 올리기 (본인 계정 이름으로 바꿔야 한다)
```

`EXPOSE`는 **표시일 뿐 포트를 열지 않습니다.** 실제로 연결하는 것은 `-p` 옵션입니다.[^expose]

### ③ 쿠버네티스에서 실행

두 가지를 만듭니다. **Pod는 프로그램을 띄우고, Service는 그 앞에서 접속을 받습니다.**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: hello-pod
  labels:
    app: hello              # ★ 이름표
spec:
  containers:
  - name: hello-container
    image: tmkube/hello     # Docker Hub에서 받아 올 이미지
    ports:
    - containerPort: 8000
---
apiVersion: v1
kind: Service
metadata:
  name: hello-svc
spec:
  selector:
    app: hello              # ★ 이 이름표가 붙은 Pod로 보낸다
  ports:
  - port: 8200              # Service가 받는 포트
    targetPort: 8000        # Pod로 보내는 포트
  externalIPs:              # 강의 방식. 1.36부터 사용 중단 (아래 보충)
  - 192.168.0.30
```

```bash
kubectl apply -f hello.yaml
kubectl get pods,svc
```

이미지를 만들어 Pod로 뜨기까지의 흐름입니다.

![이미지를 올리고 Pod로 실행하기까지의 순서](images/01/10-image-to-pod.png)

### Service는 왜 필요할까

Pod는 언제든 사라지고 새로 만들어질 수 있고, **새 Pod는 자기 IP를 새로 받습니다.** Service는 바뀌지 않는 대표 번호 역할을 하고, **이름표(label)** 로 Pod를 찾습니다.[^service]

![Service가 이름표로 Pod를 고르는 구조](images/01/11-service-selector.png)

### 헷갈리는 포트 정리

| 적는 곳 | 이름 | 뜻 | 예 |
|---|---|---|:---:|
| Service | `port` | Service가 받는 포트 | 8200 |
| Service | `targetPort` | Pod로 보내는 포트. **프로그램이 실제로 쓰는 포트와 같아야 한다** | 8000 |
| Pod | `containerPort` | 이 포트를 쓴다는 표시. 적지 않아도 포트가 막히지는 않는다[^cport] | 8000 |

> ➕ **보충: `externalIPs`는 새로 쓰지 마세요.** 보안 문제로 쿠버네티스 1.36에서 사용 중단(deprecated)됐습니다. 빠르면 1.40에서 기본으로 꺼지고, 1.43에서 완전히 지원이 끝날 예정입니다.[^extip] 외부에 열 때는 `NodePort`, `LoadBalancer` 타입이나 Gateway API를 씁니다. 연습할 때는 `externalIPs` 두 줄을 지우고 아래 명령을 쓰면 간단합니다.
>
> ```bash
> kubectl port-forward svc/hello-svc 8200:8200   # http://localhost:8200
> ```
>
> 강의 이미지 `tmkube/hello`는 2019년에 만든 **amd64용**만 있습니다.[^image] Apple Silicon Mac 같은 arm64 환경에서는 실행되지 않을 수 있으니, 그때는 ②처럼 직접 이미지를 만들어 씁니다.

### 접속이 안 될 때 확인 순서

사용자에게서 먼 쪽, 즉 Pod부터 확인합니다.

| 순서 | 확인할 것 | 명령 |
|:---:|---|---|
| 1 | Pod가 `Running`인가 | `kubectl get pods` |
| 2 | 프로그램이 오류를 내지 않았나 | `kubectl logs hello-pod` |
| 3 | Pod에 바로 붙으면 되는가 | `kubectl port-forward pod/hello-pod 8000:8000` |
| 4 | Service가 Pod를 찾았나 | `kubectl get endpointslices -l kubernetes.io/service-name=hello-svc` |

3번이 되는데 Service로는 안 된다면 **Service 쪽 문제**입니다. 4번에 Pod IP가 없으면 이름표가 서로 다른지, 있으면 `targetPort`가 맞는지 봅니다.[^debug]

## 5. 앞으로 배울 것 미리 보기

### 클러스터의 모습

![컨트롤 플레인과 노드로 이루어진 클러스터](images/01/12-cluster.png)

**노드**는 Pod가 실제로 도는 서버이고, 노드를 묶은 전체가 **클러스터**입니다. 강의의 Master는 지금 **컨트롤 플레인**이라고 부릅니다. 쿠버네티스 프로젝트가 master라는 표현을 바꾸기로 했기 때문입니다.[^cp]

### 오브젝트: 무엇을 만드나

| 오브젝트 | 한 줄 설명 |
|---|---|
| Pod | 컨테이너를 담아 실행하는 가장 작은 단위 |
| Service | Pod 앞의 바뀌지 않는 접속 지점 |
| Volume | 컨테이너가 다시 떠도 데이터를 남기거나, 컨테이너끼리 파일을 나눠 쓰는 저장 공간[^volume] |
| ConfigMap / Secret | 설정값 / 비밀번호 같은 민감한 값을 이미지 밖에 보관[^config] |
| Namespace | 클러스터 안을 팀이나 프로젝트별로 나누는 구역[^kns] |
| ResourceQuota / LimitRange | Namespace 전체의 사용량 한도 / Pod나 컨테이너 하나의 크기 제한[^quota] |

> **이름만 같은 두 namespace**: 2장의 **Linux namespace**는 프로세스를 격리하는 커널 기능이고, 여기의 **쿠버네티스 Namespace**는 오브젝트를 묶는 구역입니다. 서로 다른 것입니다.

> ➕ **보충**
> - 강의 그림에는 다른 Namespace의 Pod로 가는 화살표에 ❌가 있습니다. 하지만 기본 설정에서는 Namespace가 달라도 **통신이 막히지 않습니다.** 막으려면 NetworkPolicy가 필요합니다.[^netpol]
> - Secret은 이름과 달리 기본 설정에서 **암호화되지 않은 채** 저장됩니다. 따로 암호화를 켜고 접근 권한을 제한해야 합니다.[^secret]

### 컨트롤러: 누가 Pod를 관리하나

| 컨트롤러 | 맡는 일 | 쓰는 예 |
|---|---|---|
| ReplicaSet | Pod 개수를 유지한다 (ReplicationController는 이전 방식[^rc]) | 보통 Deployment가 대신 만들어 준다 |
| **Deployment** | ReplicaSet을 바꿔 가며 새 버전으로 배포하고 되돌린다 | 웹 서버, API 서버 |
| DaemonSet | 모든 노드(또는 고른 노드)에 Pod를 하나씩 띄운다[^ds] | 로그 수집기, 모니터링 |
| Job / CronJob | 끝나는 작업을 한 번 / 정해진 시간마다 실행한다[^cron] | 데이터 이전 / 매일 밤 백업 |

가장 자주 쓰는 Deployment는 이렇게 버전을 바꿉니다.

![Deployment가 ReplicaSet 두 개로 버전을 바꾸는 구조](images/01/13-deployment-replicaset.png)

v1 ReplicaSet은 Pod가 0개가 된 뒤에도 남아 있어, 문제가 생기면 다시 늘려 **되돌릴 수 있습니다.** 기본으로 최근 10개까지 보관합니다.[^deploy]

> ➕ **보충: 4장의 `hello-pod`는 연습용입니다.** 컨트롤러 없이 Pod만 만들었기 때문에, 삭제되거나 노드가 죽으면 **아무도 다시 만들어 주지 않습니다.** 실제 서비스는 Pod를 직접 만들지 않고 Deployment 등으로 만듭니다.[^pod]

---

## 완성된 그림

위 내용을 하나로 모으면 이렇게 됩니다.

![사용자 요청과 Pod 관리를 합친 전체 구조](images/01/14-overview.png)

Service 쪽은 **사용자의 요청이 가는 길**, Deployment 쪽은 **Pod를 관리하는 길**입니다. 둘은 서로 독립적으로 움직입니다. Pod가 바뀌어도 사용자는 계속 같은 Service로 접속합니다.

## 복습 질문

먼저 답해 보고 펼쳐 보세요.

<details>
<summary>1. 컨테이너가 VM보다 가벼운 이유와, 그 대가는?</summary>

컨테이너마다 게스트 OS를 두지 않고 호스트의 커널을 함께 쓰기 때문입니다. 그 대가로 격리가 약합니다. 커널 취약점이 뚫리면 같은 서버의 다른 컨테이너도 위험해집니다.
</details>

<details>
<summary>2. 컨테이너 하나가 메모리를 너무 많이 써서 다른 컨테이너까지 느려졌다. namespace와 cgroups 중 무엇으로 막을까?</summary>

cgroups입니다. namespace는 무엇이 보이는지를 나누고, cgroups는 얼마나 쓰는지를 제한합니다.
</details>

<details>
<summary>3. 4장의 hello-pod가 떠 있는 노드가 완전히 죽었다. 다른 노드에서 자동으로 살아날까?</summary>

살아나지 않습니다. 개수를 유지하는 컨트롤러가 없기 때문입니다. Deployment로 만들었다면 다른 노드에 새 Pod가 만들어집니다. 이때도 기존 Pod가 옮겨 가는 것이 아니며, 기본 설정에서는 노드를 이상으로 표시하고 5분 뒤에 교체가 시작됩니다.
</details>

<details>
<summary>4. Pod는 Running이고 port-forward로도 잘 되는데, Service로는 접속이 안 된다. 무엇을 볼까?</summary>

프로그램은 정상이므로 Service 설정을 봅니다. 먼저 Service의 `selector`와 Pod의 `labels`가 같은지, 그다음 `targetPort`가 프로그램이 쓰는 포트(8000)와 같은지 확인합니다.
</details>

<details>
<summary>5. Rolling Update로 배포하는데 v2가 DB 컬럼 이름을 바꿨다. 무슨 일이 생길 수 있을까?</summary>

교체하는 동안 v1과 v2가 함께 떠 있으므로, 옛 이름을 찾는 v1에서 오류가 날 수 있습니다. 새 컬럼을 먼저 추가해 두 버전이 모두 동작하게 하고, v1이 모두 사라진 뒤 옛 컬럼을 지우는 식으로 나눠서 바꿉니다. 이런 방법을 **확장 후 축소(expand and contract)** 라고 합니다.[^expand]
</details>

## 참고 자료

강의 자료 「[기초편] 기초 다지기」(김태민, 인프런)를 바탕으로 했고, 아래 문서로 내용을 확인했습니다. (확인일: 2026-12-28)

[^heal]: [Kubernetes – Self-Healing](https://kubernetes.io/docs/concepts/architecture/self-healing/)
[^hpa]: [Kubernetes – Horizontal Pod Autoscaling](https://kubernetes.io/docs/concepts/workloads/autoscaling/horizontal-pod-autoscale/)
[^controller]: [Kubernetes – Controllers](https://kubernetes.io/docs/concepts/architecture/controller/)
[^lifecycle]: [Kubernetes – Pod Lifecycle](https://kubernetes.io/docs/concepts/workloads/pods/pod-lifecycle/)
[^kcm]: [Kubernetes – kube-controller-manager (`--node-monitor-grace-period`)](https://kubernetes.io/docs/reference/command-line-tools-reference/kube-controller-manager/)
[^node]: [Kubernetes – Nodes: Node controller](https://kubernetes.io/docs/concepts/architecture/nodes/#node-controller)
[^strategy]: [HashiCorp – Zero-downtime deployments](https://developer.hashicorp.com/well-architected-framework/define-and-automate-processes/deploy/zero-downtime-deployments)
[^deploy]: [Kubernetes – Deployments](https://kubernetes.io/docs/concepts/workloads/controllers/deployment/)
[^bluegreen]: [Kubernetes Blog – Zero-downtime Deployment in Kubernetes with Jenkins](https://kubernetes.io/blog/2018/04/30/zero-downtime-deployment-kubernetes-jenkins/)
[^canary]: [Kubernetes – Managing Workloads: Canary deployments](https://kubernetes.io/docs/concepts/workloads/management/#canary-deployments)
[^dockervm]: [Docker – What is Docker?: Containers versus virtual machines](https://docs.docker.com/get-started/docker-overview/)
[^nist]: [NIST SP 800-190 – Application Container Security Guide](https://csrc.nist.gov/pubs/sp/800/190/final)
[^vmm]: [Docker – Virtual Machine Manager](https://docs.docker.com/desktop/features/vmm/)
[^ns]: [Linux man page – namespaces(7)](https://man7.org/linux/man-pages/man7/namespaces.7.html)
[^cgroups]: [Linux man page – cgroups(7)](https://man7.org/linux/man-pages/man7/cgroups.7.html)
[^vsyscall]: [Python wheel-builders – new kernel configurations breaking the manylinux docker image](https://www.python.org/pipermail/wheel-builders/2016-December/000239.html)
[^rkt]: [GitHub – rkt/rkt (Project ended)](https://github.com/rkt/rkt)
[^runtime]: [Kubernetes – Container Runtimes](https://kubernetes.io/docs/setup/production-environment/container-runtimes/)
[^dockershim]: [Kubernetes Blog – Dockershim Removal FAQ](https://kubernetes.io/blog/2022/02/17/dockershim-faq/)
[^pod]: [Kubernetes – Pods](https://kubernetes.io/docs/concepts/workloads/pods/)
[^expose]: [Docker – Dockerfile reference: EXPOSE](https://docs.docker.com/reference/dockerfile/#expose)
[^service]: [Kubernetes – Service](https://kubernetes.io/docs/concepts/services-networking/service/)
[^cport]: [Kubernetes API 소스 – Container.ports 설명](https://github.com/kubernetes/kubernetes/blob/master/staging/src/k8s.io/api/core/v1/types.go)
[^extip]: [Kubernetes Blog – v1.36: Deprecation and removal of Service ExternalIPs](https://kubernetes.io/blog/2026/05/14/kubernetes-v1-36-deprecation-and-removal-of-service-externalips/)
[^image]: [Docker Hub – tmkube/hello](https://hub.docker.com/r/tmkube/hello/tags)
[^debug]: [Kubernetes – Debug Services](https://kubernetes.io/docs/tasks/debug/debug-application/debug-service/)
[^cp]: [KEP-2067 – Rename the kubeadm "master" label and taint](https://github.com/kubernetes/enhancements/blob/master/keps/sig-cluster-lifecycle/kubeadm/2067-rename-master-label-taint/README.md)
[^volume]: [Kubernetes – Volumes](https://kubernetes.io/docs/concepts/storage/volumes/)
[^config]: [Kubernetes – ConfigMaps](https://kubernetes.io/docs/concepts/configuration/configmap/)
[^secret]: [Kubernetes – Secrets](https://kubernetes.io/docs/concepts/configuration/secret/)
[^kns]: [Kubernetes – Namespaces](https://kubernetes.io/docs/concepts/overview/working-with-objects/namespaces/)
[^quota]: [Kubernetes – Resource Quotas](https://kubernetes.io/docs/concepts/policy/resource-quotas/), [Limit Ranges](https://kubernetes.io/docs/concepts/policy/limit-range/)
[^netpol]: [Kubernetes – Network Policies](https://kubernetes.io/docs/concepts/services-networking/network-policies/)
[^rc]: [Kubernetes – ReplicationController](https://kubernetes.io/docs/concepts/workloads/controllers/replicationcontroller/)
[^ds]: [Kubernetes – DaemonSet](https://kubernetes.io/docs/concepts/workloads/controllers/daemonset/)
[^cron]: [Kubernetes – CronJob](https://kubernetes.io/docs/concepts/workloads/controllers/cron-jobs/)
[^expand]: [Martin Fowler – Parallel Change](https://martinfowler.com/bliki/ParallelChange.html)
