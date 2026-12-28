# 7. 아키텍처: 구성 요소, 네트워크, 스토리지, 로깅

> **한 줄 요약**: 쿠버네티스의 주요 부품들은 서로 직접 명령하지 않는다. 각자 **API 서버에 적힌 "원하는 상태"를 지켜보다가 자기 일만 한다.** 네트워크, 스토리지, 로그는 정해진 규격(CNI, CSI 등)에 맞는 도구를 골라 끼운다.

앞 장에서는 무엇을 만드는지(Pod, Service, PVC)를 봤습니다. 이 장에서는 **그것을 만들었을 때 안에서 무슨 일이 일어나는지** 봅니다. `➕ 보충`은 강의 자료에 없어 덧붙인 내용입니다. 이 장은 강의 이후 바뀐 것이 많아, 바뀐 부분은 이유와 함께 적었습니다.

## 한눈에 보기

| 순서 | 궁금한 점 | 맡는 부품 | 핵심 |
|:---:|---|---|---|
| 1 | Pod를 만들라고 하면 누가 움직이나 | apiserver, etcd, scheduler, controller-manager, kubelet | 각자 API 서버를 지켜보다가 자기 차례에 일한다 |
| 2 | 다른 노드의 Pod와 어떻게 통신하나 | CNI 플러그인 (Calico 등) | 모든 Pod가 고유한 IP로 서로 통신한다 |
| 3 | Service IP는 어떻게 Pod로 이어지나 | kube-proxy + 커널 | 커널 규칙이 목적지 주소를 Pod IP로 바꾼다 |
| 4 | 저장소 회사마다 다른 제품을 어떻게 붙이나 | CSI 드라이버 | 표준 규격에 맞춰 끼운다 |
| 5 | Pod가 사라지면 로그는 어떻게 보나 | 노드 에이전트 + 로그 저장소 | 노드 밖으로 모아 둔다 |

### 강의 이후 바뀐 것

| 강의 내용 | 지금 |
|---|---|
| kubelet이 `docker run`을 한다 | containerd, CRI-O에 CRI 규격으로 요청한다 (1.24에서 dockershim 제거)[^c124] |
| 네트워크 플러그인 kubenet | dockershim과 함께 1.24에서 제거[^c124] |
| kube-proxy의 userspace 모드 | 1.26에서 제거[^c126] |
| kube-proxy의 IPVS 모드 | 1.35부터 사용 중단. 후속은 nftables[^vip] |
| 내장 볼륨 플러그인 (AWS, GCP, CephFS 등) | 대부분 제거되고 CSI 드라이버로 이동[^voltypes] |
| Promtail | 2026-03-02 지원 종료. Grafana Alloy로 이동[^promtail] |

---

## 1. 구성 요소: 누가 무슨 일을 할까

![API 서버를 중심으로 연결된 컨트롤 플레인과 노드의 구성 요소](images/07/01-components.png)

| 위치 | 부품 | 하는 일[^components] | 비유 (식당) |
|---|---|---|---|
| 컨트롤 플레인 | **kube-apiserver** | 모든 요청을 받는 창구 | 주문 창구 |
| 컨트롤 플레인 | **etcd** | 클러스터의 상태를 저장하는 데이터베이스 | 주문 장부 |
| 컨트롤 플레인 | **kube-scheduler** | 아직 자리가 없는 Pod에 노드를 정해 준다 | 자리 배정 |
| 컨트롤 플레인 | **kube-controller-manager** | Deployment, ReplicaSet 같은 컨트롤러를 모아 실행한다 | 매니저 |
| 노드 | **kubelet** | 자기 노드에 배정된 Pod를 실행하고 상태를 보고한다 | 요리사 |
| 노드 | **컨테이너 런타임** | 컨테이너를 실제로 실행한다 (containerd, CRI-O) | 조리 도구 |
| 노드 | **kube-proxy** | Service로 온 요청을 Pod로 보내는 규칙을 만든다 | 안내 표지판 |

강의의 Master가 컨트롤 플레인입니다([1장](1_Kubernetes_basics_container_pod_service.md)). 클라우드에서는 cloud-controller-manager가 더해지고, kube-proxy의 역할을 직접 하는 네트워크 플러그인을 쓰면 kube-proxy가 없을 수도 있습니다.[^arch]

### 핵심 원리: 명령하지 않고 지켜본다 (watch)

**불편한 점**: 부품끼리 직접 명령하면 하나가 멈췄을 때 명령이 사라집니다. "바뀐 것 있어?"라고 계속 물어보면 부하가 커집니다.
**해결**: 부품마다 API 서버에 **watch**를 걸어 둡니다. 한 번 연결해 두면 변경이 생길 때마다 API 서버가 알려 줍니다. 연결이 끊겨도 마지막으로 본 지점부터 다시 이어 받을 수 있습니다.[^watch]

### Pod 하나가 만들어지는 과정

![Pod 생성 요청이 스케줄러와 kubelet을 거쳐 실행되는 순서](images/07/02-pod-creation.png)

1. API 서버가 Pod 정보를 etcd에 저장합니다. 아직 **적어 두기만 한 상태**입니다.
2. 스케줄러가 노드가 정해지지 않은 Pod를 발견합니다. 조건에 맞지 않는 노드를 걸러 내고(filtering), 남은 노드에 점수를 매겨(scoring) 고릅니다.[^scheduler] 자세한 조건은 [4장](4_Pod_lifecycle_probe_qos_scheduling.md)에 있습니다.
3. 그 노드의 kubelet이 자기 몫의 Pod를 발견하고 런타임에 실행을 맡깁니다.

> **강의와 다르게 쓴 부분**
> - 강의 그림에는 kubelet이 **kube-proxy에게** 네트워크를 만들게 하는 화살표(Create Network)가 있습니다. 실제로 Pod의 네트워크는 **런타임이 CNI 플러그인을 불러** 만듭니다.[^criarch] kube-proxy는 Service 규칙만 맡습니다.
> - `docker run` 대신 **CRI**(Container Runtime Interface, kubelet과 런타임 사이의 표준 규격)로 요청합니다.[^cri]

### Deployment로 만들면

앞에 두 단계가 더 붙습니다. 컨트롤러들도 서로 부르지 않고, 각자 API 서버를 지켜보다가 다음 오브젝트를 만들어 저장합니다.

![Deployment에서 ReplicaSet, Pod로 이어지는 생성 과정](images/07/03-deployment-creation.png)

그래서 **어디서 멈췄는지 보면 어느 부품이 문제인지 알 수 있습니다.**

| 멈춘 모습 | 의심할 곳 |
|---|---|
| Deployment는 있는데 ReplicaSet이 없다 | controller-manager |
| Pod가 `Pending`이고 노드가 비어 있다 | 스케줄러, 또는 조건에 맞는 노드가 없음 |
| 노드는 정해졌는데 `ContainerCreating`에서 멈춘다 | 그 노드의 kubelet, 런타임, CNI, 볼륨 |

### 컨트롤 플레인은 누가 띄울까: 스태틱 Pod

**고민**: Pod를 띄우려면 API 서버가 필요한데, API 서버도 Pod로 띄우고 싶습니다. 처음 하나는 누가 띄울까요?
**해결**: kubelet은 API 서버가 없어도 **정해진 폴더의 YAML을 읽어 직접 Pod를 띄울 수 있습니다.** 이것이 **스태틱 Pod(static Pod)** 입니다.[^static] 설치 도구 kubeadm이 이 방식을 씁니다.[^kubeadm]

```
/etc/kubernetes/manifests/
├── etcd.yaml
├── kube-apiserver.yaml
├── kube-controller-manager.yaml
└── kube-scheduler.yaml
```

이 폴더의 파일을 고치면 kubelet이 알아채고 Pod를 다시 만듭니다. 백업 파일을 **같은 폴더에 두면 안 됩니다.** kubelet은 점(`.`)으로 시작하지 않는 파일을 모두 읽습니다.[^static]

> **강의와 다르게 쓴 부분**: 강의 그림에는 `kube-proxy.yaml`도 이 폴더에 있습니다. kubeadm은 kube-proxy를 스태틱 Pod가 아니라 **DaemonSet**으로 설치합니다.[^kubeadm]

## 2. Pod 네트워크: Pod끼리 어떻게 통신할까

### IP 대역이 세 가지다

| 대역 | 누구의 IP인가 | 강의의 예 |
|---|---|---|
| 노드 네트워크 | 서버(노드) | `192.168.59.22`, `192.168.59.23` |
| **Pod 네트워크** | Pod | `20.96.0.0/12` (`20.96.0.0` ~ `20.111.255.255`) |
| **Service 네트워크** | Service. 어떤 장치에도 붙지 않는 가상 IP | `10.96.0.0/12` (kubeadm 기본값[^svccidr]) |

**세 대역은 서로 겹치면 안 됩니다.**[^apiserver] 겹치면 어디로 보낼지 헷갈려 통신이 꼬입니다.

> ➕ **보충: 강의의 `20.x` 대역은 따라 쓰지 마세요.** 사설 IP는 `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`뿐이고[^rfc1918], `20.96.0.0`은 Microsoft에 할당된 공인 IP입니다.[^arin] 이 대역을 Pod에 쓰면 같은 주소를 쓰는 실제 인터넷 서버에 접속하지 못할 수 있습니다. 아래 설명에서는 강의와 맞춰 보기 쉽도록 그대로 씁니다.

### 한 Pod 안: IP 하나를 함께 쓴다

같은 Pod의 컨테이너들은 **네트워크 namespace**(네트워크를 나누는 커널 기능, [1장](1_Kubernetes_basics_container_pod_service.md))를 함께 씁니다. IP가 하나이고 서로 `localhost`로 부를 수 있는 대신, 같은 포트를 두 컨테이너가 쓸 수는 없습니다.

![Pod IP로 온 요청이 포트에 따라 컨테이너로 나뉘는 구조](images/07/04-pod-network-namespace.png)

**고민**: 앱 컨테이너가 죽었다 살아날 때마다 IP가 바뀌면 곤란합니다.
**해결**: 아무 일도 하지 않고 자리만 지키는 **pause 컨테이너**가 네트워크를 붙잡고 있습니다. 앱이 재시작돼도 Pod의 IP는 그대로입니다. Pod 자체가 새로 만들어지면 IP도 바뀝니다.

> ➕ **보충: 만드는 순서와 런타임별 차이.** containerd는 네트워크 namespace를 먼저 만들어 CNI로 IP를 붙인 다음, pause를 그 안에 넣습니다.[^criarch] CRI-O는 런타임이 namespace를 직접 관리해서, 기본 설정에서는 대부분 pause를 띄우지 않습니다.[^crio] pause가 안 보여도 고장이 아닙니다.

### 노드 안: 브리지 방식과 라우팅 방식

**CNI**(Container Network Interface)는 Pod에 네트워크를 연결하는 플러그인의 표준 규격입니다. 쿠버네티스는 "모든 Pod는 NAT(주소 바꾸기) 없이 서로 통신할 수 있어야 한다"는 규칙만 정하고, 실제 연결은 플러그인에 맡깁니다.[^model] Calico, Cilium, Flannel 등이 있습니다. 강의에 나온 Weave Net은 저장소가 보관 처리되어 개발이 멈췄습니다.[^weave]

![브리지를 쓰는 kubenet과 라우팅을 쓰는 Calico 비교](images/07/05-bridge-vs-route.png)

| | kubenet (강의 비교용) | Calico |
|---|---|---|
| 노드 안 연결 | 가상 스위치(브리지) `cbr0`에 Pod를 모두 꽂는다[^kubenet] | Pod마다 `cali…` 인터페이스를 두고 노드가 **라우터**처럼 길을 찾아 준다[^calicopath] |
| 노드 사이 통신 | 스스로 하지 못한다. 클라우드 라우팅 등이 필요하다[^kubenet] | 직접 처리한다 |
| 통신 제한 (NetworkPolicy) | 지원하지 않는다[^kubenet] | Pod로 드나드는 길목에서 규칙을 적용한다 |
| 현재 상태 | **1.24에서 제거** | 사용 중 |

> **강의와 다르게 쓴 부분**: 강의 그림은 노드 하나가 `20.109.0.0/16`을 통째로 쓰는 것처럼 보입니다. Calico의 기본 설치 예시는 **`/26`(IP 64개) 블록** 단위이고[^calicocr], 블록은 필요할 때마다 노드에 나눠 줍니다.[^ippool]

### 노드 사이: 겉봉투로 감싸서 보낸다

**문제**: Pod D(노드 2)가 Pod B(노드 1)로 보냅니다. 그런데 중간의 회사 네트워크 장비는 노드 IP만 알고 `20.111.156.7` 같은 Pod IP는 모릅니다.
**해결**: **오버레이(overlay)** 방식은 원래 패킷을 노드 IP가 적힌 겉봉투에 넣어 보냅니다. 회사 우편물을 큰 봉투에 담아 지점으로 보내고, 지점에서 뜯어 담당자에게 주는 것과 같습니다.

![Pod 패킷을 노드 IP로 감싸 보내고 도착해서 벗기는 과정](images/07/06-ipip.png)

겉봉투에는 보내는 노드와 받는 노드의 IP가, 속봉투에는 두 Pod의 IP가 적힙니다. Calico는 두 가지 방식을 지원합니다.

| 방식 | 추가되는 크기 (IPv4)[^mtu] | 특징[^overlay] |
|---|:---:|---|
| IPIP | 20바이트 | 가볍다. IPv4만 되고 Azure처럼 지원하지 않는 환경이 있다 |
| VXLAN | 50바이트 | 조금 더 크지만 쓸 수 있는 환경이 더 많다 |

> ➕ **보충: 항상 감싸는 것은 아닙니다.** 네트워크가 Pod IP까지 가는 길을 알고 있으면 감쌀 필요가 없고, Calico도 가능하면 **감싸지 않기를 권합니다.** 감싸야 한다면 서브넷을 넘을 때만 감싸는 `CrossSubnet` 옵션을 권합니다.[^overlay] 기본값은 설치 방법에 따라 다릅니다. 매니페스트(`calico.yaml`)는 항상 IPIP[^calicoyaml], Operator 설치 예시는 VXLAN CrossSubnet입니다.[^calicocr]

## 3. Service 네트워크: 가상 IP가 어떻게 Pod로 이어질까

Pod IP는 바뀌므로 앞에 Service를 둡니다([2장](2_Objects_pod_service_volume_configmap_namespace.md)). 그런데 Service IP는 **어떤 장치에도 붙어 있지 않은 가상의 주소**입니다. 누가 받아서 Pod로 넘길까요?

### 이름에서 Pod까지

1. **이름 → Service IP**: Pod가 `service-1`을 부르면 클러스터 DNS가 Service IP를 알려 줍니다. 지금 DNS 서버는 **CoreDNS**이고, Service 이름만 호환을 위해 예전 이름 `kube-dns`를 씁니다.[^dns]
2. **Service IP → Pod IP**: 노드의 커널에 있는 규칙이 목적지 주소를 바꿉니다. 이 규칙을 만드는 것이 **kube-proxy**입니다.

![kube-proxy는 규칙을 쓰고 실제 패킷은 커널이 처리하는 구조](images/07/07-kube-proxy.png)

굵은 선이 실제 패킷입니다. 이름은 proxy(대리인)지만, 지금의 모드에서 **패킷은 kube-proxy를 거치지 않습니다.** 어떤 Pod가 연결 대상인지는 **EndpointSlice**(강의의 Endpoint를 대신하는 오브젝트, [5장](5_Objects_headless_service_storage_auth_dashboard.md))에 적혀 있고, kube-proxy는 이것을 지켜보다가 규칙을 고칩니다.[^vip]

### Proxy 모드: 규칙을 어디에 쓸까

| 모드 (Linux) | 동작 | 현재 상태 |
|---|---|---|
| userspace | 패킷이 kube-proxy 프로그램을 직접 거친다[^userspace] | **1.26에서 제거**[^c126] |
| **iptables** | 커널의 iptables 규칙이 Pod를 무작위로 골라 보낸다 | **기본값** (1.38 문서 기준) |
| IPVS | 커널의 로드밸런서 기능을 쓴다. 분배 방식을 고를 수 있다 | **1.35부터 사용 중단**, 1.40에서 기본으로 꺼지고 1.43에서 제거 예정 |
| **nftables** | iptables의 후속 기술. 규칙이 많아도 빠르다. 커널 5.13 이상 필요 | 1.33부터 정식[^ipvsblog]. 앞으로 기본값이 될 예정 |

상태는 공식 문서로 확인했습니다.[^vip] "부하가 크면 IPVS"는 예전 조언입니다. 지금 IPVS를 쓰고 있다면 **1.36 이상, 커널 5.13 이상에서 nftables로** 옮기는 것이 권장됩니다.[^ipvsblog]

### ClusterIP: 클러스터 안에서 부를 때

![Service IP가 출발 노드에서 Pod IP로 바뀌는 흐름](images/07/08-clusterip.png)

주소는 **보내는 쪽 노드에서** 바뀝니다. 그 뒤는 2절의 Pod 네트워크와 똑같습니다. 즉 Service 네트워크는 Pod 네트워크 **위에** 얹힌 한 겹입니다. Pod끼리 통신이 안 되면 Service도 안 됩니다.

### NodePort: 밖에서 부를 때

![NodePort로 들어온 요청이 다른 노드의 Pod로 가는 흐름](images/07/09-nodeport.png)

NodePort를 만들면 노드마다 같은 포트가 열리고, **Pod가 없는 노드로 와도** Pod가 있는 노드로 넘겨 줍니다.

- 강의의 예시 포트 `38080`은 **기본 범위(30000~32767)를 벗어나** 기본 설정에서는 만들 수 없습니다.[^nodeport] 그래서 그림에는 `30080`을 썼습니다.
- 기본 설정에서는 보낸 사람의 IP가 **노드 IP로 바뀝니다.** 앱 로그에 실제 사용자 IP가 안 보이는 이유입니다. `externalTrafficPolicy: Local`로 하면 IP가 유지되지만, 그 노드에 Pod가 없으면 요청이 버려집니다.[^sourceip]

## 4. 스토리지: 다양한 저장소를 어떻게 붙일까

### 복습: PVC, PV, StorageClass

앱은 **PVC**로 "10Gi 주세요"라고 요청하고, 실제 저장소 정보는 **PV**에 있습니다. 둘을 잇는 방법은 세 가지입니다.

| 방법 | PV는 누가 만드나 | 연결 기준 |
|---|---|---|
| 기본 | 관리자가 미리 | 용량, 접근 방식이 맞는 PV |
| StorageClass로 묶기 | 관리자가 미리 | 위 조건 + **같은 StorageClass 이름** |
| **동적 프로비저닝** | **프로비저너가 자동으로** | PVC마다 새로 만든다 |

![PVC가 StorageClass를 거쳐 PV를 자동으로 만드는 과정](images/07/10-dynamic-provisioning.png)

사용법은 [5장](5_Objects_headless_service_storage_auth_dashboard.md)에서 다룹니다. 여기서는 **프로비저너 뒤쪽**을 봅니다.

### 왜 CSI가 나왔을까

**불편했던 점**: 예전에는 AWS, CephFS 같은 저장소 연결 코드가 **쿠버네티스 본체 안에** 들어 있었습니다(in-tree). 새 저장소를 추가하려면 쿠버네티스 코드를 고쳐야 했습니다.[^volumes]
**나온 것**: **CSI**(Container Storage Interface). 저장소 회사가 규격에 맞는 드라이버를 **따로** 만들고 배포합니다. 가전제품이 콘센트 규격만 맞으면 되는 것과 같습니다.

그 결과 강의 그림의 내장 플러그인은 대부분 사라졌습니다.

| 강의에 나온 플러그인 | 현재[^voltypes] |
|---|---|
| hostPath, NFS | 내장으로 남아 있음 |
| AWS EBS, Azure Disk | 1.27에서 제거 → CSI 드라이버 |
| GCP(GCE) Persistent Disk | 1.28에서 제거 → CSI 드라이버 |
| CephFS | 1.31에서 제거 → Ceph CSI 드라이버 |
| Cinder, GlusterFS | 1.26에서 제거 (Cinder는 CSI 드라이버로) |
| StorageOS | 1.25에서 제거 |

`hostPath`는 보안 위험이 커서 공식 문서가 되도록 쓰지 말라고 합니다.[^voltypes] 로그 수집기처럼 노드의 파일을 읽어야 할 때 정도에 씁니다.

### CSI 드라이버의 구조

![CSI의 컨트롤러 플러그인과 노드 플러그인](images/07/11-csi.png)

| | 컨트롤러 플러그인 | 노드 플러그인 |
|---|---|---|
| 하는 일 | 볼륨을 **만들고 노드에 연결**한다 | 볼륨을 **Pod에 마운트**한다 |
| 어디서 도나 | 아무 노드에서나 (Deployment, StatefulSet) | 모든 노드 (DaemonSet) |

드라이버 옆에는 쿠버네티스 쪽 일을 대신하는 공용 도우미(사이드카)가 붙습니다. 덕분에 저장소 회사는 자기 저장소를 다루는 코드만 만들면 됩니다.[^csideploy]

| 사이드카 | 지켜보는 것 | 하는 일[^csisidecar] |
|---|---|---|
| provisioner | PVC | 볼륨과 PV를 만든다 |
| attacher | VolumeAttachment | 볼륨을 노드에 연결한다 |
| resizer | PVC의 용량 변경 | 볼륨을 늘린다 |
| snapshotter | VolumeSnapshotContent | 스냅샷(특정 시점의 사본)을 만든다 |

> ➕ **보충**: 강의 그림에서 snapshotter만 점선인 것처럼, 스냅샷은 추가 기능입니다. 스냅샷용 CRD와 snapshot controller가 클러스터에 따로 있어야 합니다. 사용자가 `VolumeSnapshot`을 만들면 snapshot controller가 `VolumeSnapshotContent`를 만들고, snapshotter는 그것을 보고 움직입니다.[^snapshot]

### 예: Longhorn은 어떻게 저장할까

**Longhorn**은 노드의 디스크를 모아 블록 스토리지로 만들어 주는 도구입니다. 강의에 함께 나온 OpenEBS도 노드의 디스크를 쓰는데, 한 노드에만 저장하는 방식과 여러 노드에 복제하는 방식 중에서 고릅니다.[^openebs]

![Longhorn의 Manager, Engine, 복제본 관계](images/07/12-longhorn.png)

- **Manager**: 노드마다 하나. CSI 플러그인과 UI의 요청을 받아 볼륨을 관리합니다.
- **Engine**: 볼륨마다 하나. **Pod와 같은 노드에서** 돌면서, 쓰기를 여러 노드의 복제본에 **동시에** 반영합니다. 복제본이 N개면 N−1개가 고장 나도 데이터를 쓸 수 있습니다.[^longhorn]
- 강의 그림의 **iSCSI**는 네트워크로 디스크를 연결하는 규격입니다. 기본 엔진(V1)이 이것으로 볼륨을 노드에 보여 주므로, **노드마다 `open-iscsi` 같은 패키지가 있어야 합니다.**[^longhorn]

### 스토리지 종류와 접근 방식

| 종류 | 특징 | 흔한 용도 | 예 |
|---|---|---|---|
| **블록** | 디스크를 통째로 받는다. 보통 한 노드에서만 쓴다 | DB (StatefulSet, [6장](6_Controllers_statefulset_ingress_autoscaler.md)) | AWS EBS, Ceph RBD, Longhorn |
| **파일** | 폴더를 여러 곳에서 함께 쓴다 | 공유 데이터 (Deployment) | NFS, CephFS |
| **오브젝트** | HTTP API로 파일을 넣고 꺼낸다 | 이미지, 백업, 로그 보관 | AWS S3 |

![RWO는 한 노드에서만, RWX는 여러 노드에서 쓰는 비교](images/07/13-access-modes.png)

| 접근 방식 | 줄임말 | 뜻[^access] |
|---|:---:|---|
| ReadWriteOnce | RWO | **한 노드**에서 읽고 쓴다. 같은 노드라면 Pod 여러 개도 가능 |
| ReadOnlyMany | ROX | 여러 노드에서 읽기만 한다 |
| ReadWriteMany | RWX | 여러 노드에서 읽고 쓴다 |
| ReadWriteOncePod ➕ | RWOP | 클러스터 전체에서 **Pod 하나만** 쓴다 (1.29 정식, CSI 전용) |

**자주 하는 오해**

- **RWO의 Once는 Pod 하나가 아니라 노드 하나입니다.** Pod 하나로 막으려면 RWOP를 씁니다.
- 접근 방식은 주로 **PVC와 PV를 짝지을 때** 쓰입니다. ROX로 만들었다고 쓰기가 반드시 막히는 것은 아닙니다.[^access]
- 줄임말은 강의의 `RWM`, `ROM`이 아니라 **`RWX`, `ROX`** 입니다.

> ➕ **보충**
> - **오브젝트 스토리지는 보통 볼륨으로 붙이지 않습니다.** 앱이 HTTP API로 직접 씁니다. 버킷을 쿠버네티스에서 만들고 관리하기 위한 별도 규격(COSI)이 개발되고 있습니다.[^cosi]
> - 강의에서 Longhorn은 블록 전용이지만, 지금은 **RWX도 됩니다.** 볼륨 앞에 NFS 서버 Pod를 띄워 공유합니다.[^lhrwx]

### 핵심 YAML

```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: longhorn-db
provisioner: driver.longhorn.io           # 담당 CSI 드라이버 이름 (설치한 것과 같아야 한다)
reclaimPolicy: Retain                     # PVC를 지워도 데이터를 남긴다 (기본값은 Delete)
allowVolumeExpansion: true                # 나중에 용량을 늘릴 수 있게 한다
volumeBindingMode: WaitForFirstConsumer   # Pod가 갈 노드를 정한 뒤 볼륨을 만든다
parameters:
  numberOfReplicas: "3"                   # Longhorn 전용 설정: 복제본 수
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: db-data
spec:
  storageClassName: longhorn-db           # ★ 위 StorageClass
  accessModes:
  - ReadWriteOnce
  resources:
    requests:
      storage: 10Gi
---
apiVersion: v1
kind: Pod
metadata:
  name: db
spec:
  containers:
  - name: app
    image: busybox:1.28
    command: ["sh", "-c", "date >> /data/started.log && sleep 3600"]
    volumeMounts:
    - name: data
      mountPath: /data
  volumes:
  - name: data
    persistentVolumeClaim:
      claimName: db-data                  # ★ 위 PVC
```

`volumeBindingMode`의 기본값은 PVC를 만들자마자 볼륨을 만드는 `Immediate`입니다. 특정 존이나 노드에서만 쓸 수 있는 저장소라면 Pod가 갈 수 없는 곳에 볼륨이 생길 수 있어 `WaitForFirstConsumer`가 안전합니다.[^sc]

## 5. 로깅과 모니터링

용어부터 구분하면, **로그**는 앱이 남긴 글이고 **메트릭**은 CPU 사용량 같은 숫자입니다. 강의는 이를 두 갈래로 나눕니다.

| | Core Pipeline | Service Pipeline |
|---|---|---|
| 무엇 | `kubectl`로 바로 보는 기본 기능 | 따로 설치하는 수집, 저장, 화면 도구 |
| 볼 수 있는 것 | **지금 있는** Pod의 로그와 현재 사용량 | 지난 기록, 여러 Pod를 한꺼번에 검색, 그래프, 알림 |
| 예 | `kubectl logs`, `kubectl top` | Loki, Elasticsearch, Prometheus, Grafana |

### 기본 기능: kubectl logs

![앱의 출력이 노드의 파일로 저장되고 kubectl logs로 읽히는 구조](images/07/14-node-logging.png)

앱이 **stdout/stderr**(화면 출력)로 내보낸 내용을 런타임이 노드의 파일로 저장하고, `kubectl logs`는 kubelet을 통해 그 파일을 읽습니다.[^logging]

| 경로 | 내용 |
|---|---|
| `/var/log/pods/<네임스페이스>_<Pod>_<UID>/<컨테이너>/0.log` | 실제 로그. 숫자는 재시작 횟수[^logpath] |
| `/var/log/containers/<Pod>_<네임스페이스>_<컨테이너>-<컨테이너ID>.log` | 위 파일을 가리키는 바로가기[^loglink] |

**앱이 컨테이너 안의 파일(`/log/app/app.log`)에만 쓰면 `kubectl logs`에는 나오지 않습니다.** 되도록 stdout으로 내보내세요.

> **강의와 다르게 쓴 부분**
> - 강의는 Docker가 `/var/lib/docker/`에 쓴 파일을 `/var/log/`에서 바로가기로 연결합니다. 지금은 containerd 같은 런타임이 **`/var/log/pods/`에 바로 씁니다.**
> - 로그 파일 정리(로테이션)도 Docker의 `daemon.json`이 아니라 **kubelet**이 합니다. 기본값은 파일당 10Mi, 5개입니다.[^logging]

> ➕ **보충: `kubectl logs`의 한계.** 최신 파일 하나만 보여 줍니다. 로그가 40Mi여도 최대 10Mi까지만 나옵니다. 그리고 Pod가 노드에서 쫓겨나면 **로그도 함께 사라집니다.**[^logging] 그래서 노드 밖에 모아 둬야 합니다.

**로그 말고 함께 볼 것**

| 이름 | 내용 | 확인 |
|---|---|---|
| **Event** | 스케줄링 실패, 이미지 받기 실패처럼 쿠버네티스가 남긴 기록. **기본 1시간만 보관**[^apiserver] | `kubectl describe pod <Pod>` |
| **종료 메시지** | 앱이 죽기 직전 `/dev/termination-log`에 남긴 짧은 이유 (컨테이너당 최대 4096바이트)[^term] | 〃 |

### 기본 기능: kubectl top

![metrics-server가 kubelet에서 사용량을 모으는 구조](images/07/16-core-pipeline.png)

kubelet에 들어 있는 **cAdvisor**가 컨테이너의 사용량을 재고, **metrics-server**가 노드마다 돌며 가져옵니다.[^metrics] `kubectl top`과 HPA([6장](6_Controllers_statefulset_ingress_autoscaler.md))가 이 값을 씁니다. metrics-server는 오토 스케일링용이라 **모니터링 용도로는 쓰지 말라**고 합니다.[^ms] 지난 기록이 필요하면 Prometheus 같은 도구를 씁니다.

### 로그를 모으는 세 가지 방법

![노드 에이전트, 스트리밍 사이드카, 에이전트 사이드카 비교](images/07/15-cluster-logging.png)

| 방법 | 언제 쓰나 | 단점[^logging] |
|---|---|---|
| ① **노드 에이전트** | 기본 선택. 앱을 고칠 필요가 없고 노드마다 하나면 된다 | 앱이 stdout으로 내보내야 한다 |
| ② 스트리밍 사이드카 | 앱이 파일에만 쓰거나, access 로그와 app 로그를 나누고 싶다 | 같은 로그가 두 번 저장된다 |
| ③ 에이전트 사이드카 | 앱마다 수집 방식이 달라야 한다 | 자원을 많이 쓰고 `kubectl logs`로 볼 수 없다 |

앱이 로그 저장소로 직접 보내는 방법도 있습니다. 강의의 Docker 로그 드라이버로 에이전트에 바로 보내는 방식은 Docker를 런타임으로 쓰던 때의 방법입니다.

<details>
<summary>② 스트리밍 사이드카 YAML 펼쳐 보기</summary>

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: web
spec:
  initContainers:
  - name: access-log                 # access.log를 stdout으로 내보내는 사이드카
    image: busybox:1.28
    restartPolicy: Always            # ★ 이 줄이 있으면 계속 실행되는 사이드카가 된다 (1.33 정식)
    args: ["/bin/sh", "-c", "tail -n+1 -F /log/access.log"]
    volumeMounts:
    - name: logs
      mountPath: /log
  containers:
  - name: app
    image: busybox:1.28
    args:
    - /bin/sh
    - -c
    - "while true; do echo \"$(date) GET /\" >> /log/access.log; sleep 1; done"
    volumeMounts:
    - name: logs
      mountPath: /log
  volumes:
  - name: logs
    emptyDir: {}                     # 두 컨테이너가 함께 쓰는 폴더
```

```bash
kubectl logs web -c access-log       # 사이드카 이름을 지정해서 본다
```

공식 문서의 예제를 줄여서 만들었습니다.[^sidecar]

</details>

### 수집 도구 조합

어떤 조합이든 **수집 → 저장과 검색 → 화면**의 세 부분입니다.

| 이름 | 수집 | 저장과 검색 | 화면 | 다루는 것 |
|---|---|---|---|---|
| ELK | Logstash | Elasticsearch | Kibana | 로그 |
| EFK | Fluentd, Fluent Bit | Elasticsearch | Kibana | 로그 |
| PLG (Loki) | ~~Promtail~~ → **Alloy** | Loki | Grafana | 로그 |
| Prometheus | Exporter | Prometheus | Grafana | **메트릭** |

- **Loki와 Elasticsearch의 차이**: Loki는 로그 내용이 아니라 **라벨만 색인**해서 저장 비용이 적습니다.[^loki] 대신 본문 검색은 라벨로 범위를 좁힌 뒤 하는 것이 좋습니다.
- **Prometheus는 가져오고(pull), Loki는 받습니다(push).** Prometheus가 Exporter에 접속해 숫자를 읽어 가고[^prom], 로그는 에이전트가 Loki로 보냅니다.[^loki]
- Fluent Bit은 Fluentd보다 훨씬 가볍고, 공식 문서는 Fluent Bit을 차세대 도구로 소개합니다.[^fluent]

### 예: Loki 구성 (강의의 PLG)

![에이전트가 로그를 Loki로 보내고 Grafana가 조회하는 구조](images/07/17-loki-stack.png)

앞에서 배운 것이 모두 쓰입니다.

| 부품 | 컨트롤러 | 이유 |
|---|---|---|
| 수집 에이전트 | DaemonSet ([3장](3_Controllers_replicaset_deployment_daemonset_job.md)) | 노드마다 로그 파일을 읽어야 한다 |
| Loki | StatefulSet ([6장](6_Controllers_statefulset_ingress_autoscaler.md)) | 데이터를 저장한다 |
| Grafana | Deployment ([3장](3_Controllers_replicaset_deployment_daemonset_job.md)) | 화면만 보여 준다 |

강의처럼 컨트롤 플레인 노드의 로그도 모으려면 에이전트에 toleration이 필요합니다([4장](4_Pod_lifecycle_probe_qos_scheduling.md)).

> ➕ **보충: Promtail은 새로 쓰지 마세요.** 2026년 3월 2일에 지원이 끝났습니다. 후속은 **Grafana Alloy**이고, Promtail 설정을 바꿔 주는 변환 도구가 있습니다.[^promtail]

---

## 6. 실무에서 자주 겪는 문제

| 증상 | 의심할 곳 | 확인 명령 |
|---|---|---|
| Pod가 계속 `Pending` | 자원 부족, 노드 조건, PVC 연결 안 됨 | `kubectl describe pod <Pod>`의 Events |
| `ContainerCreating`에서 멈춤 | CNI 플러그인, 볼륨 마운트 | `kubectl describe pod <Pod>`, `kubectl get pods -A -o wide` |
| 노드가 `NotReady` | kubelet, 런타임, CNI | 노드에서 `journalctl -u kubelet`, `crictl ps` |
| PVC가 `Pending` | StorageClass 이름, CSI 드라이버. `WaitForFirstConsumer`면 Pod가 생길 때까지는 정상 | `kubectl describe pvc <PVC>` |
| 재시작 전 로그를 보고 싶다 | 앱이 죽고 다시 떴음 | `kubectl logs <Pod> --previous` |
| `kubectl top`이 안 된다 | metrics-server 미설치 또는 오류 | `kubectl get apiservices`, `kubectl get pods -n kube-system` |

### 통신이 안 될 때는 아래층부터

Service는 Pod 네트워크 위에 있으므로 **Pod IP → Service IP → 이름** 순서로 확인합니다. 먼저 접속을 시험할 임시 Pod를 띄웁니다.

```bash
kubectl run tmp -it --rm --restart=Never --image=busybox:1.28 -- sh
```

| 순서 | 임시 Pod 안에서 | 안 되면 볼 곳 |
|:---:|---|---|
| 1 | `wget -qO- <Pod IP>:<포트>` | 앱, CNI 플러그인, NetworkPolicy |
| 2 | `wget -qO- <Service IP>:<포트>` | `kubectl get endpointslices`가 비었는지, kube-proxy |
| 3 | `nslookup <Service 이름>` | CoreDNS: `kubectl get pods -n kube-system -l k8s-app=kube-dns` |

1번이 **같은 노드에서는 되고 다른 노드에서만 안 되면** 노드 사이 구간을 봅니다.

- 노드 방화벽이 IPIP나 VXLAN을 막고 있지 않은가
- 노드에서 `sysctl net.ipv4.ip_forward`가 `1`인가. 0이면 노드가 패킷을 넘겨 주지 않습니다.[^runtimes]
- **작은 요청은 되는데 큰 응답만 멈추면 MTU**(한 번에 보낼 수 있는 최대 크기)를 의심합니다. 겉봉투 크기만큼 줄여야 합니다. 노드가 1500이면 IPIP는 1480, VXLAN은 1450입니다. Calico는 기본으로 자동 설정합니다.[^mtu]

Calico Pod의 위치는 설치 방법에 따라 다르므로 `kubectl get pods -A -l k8s-app=calico-node`로 찾습니다. BGP로 경로를 주고받는 구성이라면 해당 노드에서 `sudo calicoctl node status`로 연결 상태를 봅니다.[^calicoctl]

## 완성된 그림

![컨트롤 플레인, 네트워크, 스토리지, 로깅을 합친 전체 구조](images/07/18-overview.png)

쿠버네티스 본체는 **①의 원하는 상태를 맞추는 일**에 집중하고, 런타임(CRI), 네트워크(CNI), 스토리지(CSI)는 규격만 정해 두었습니다. 그래서 Docker가 containerd로, 내장 플러그인이 CSI 드라이버로 바뀌어도 **우리가 쓰는 Pod와 PVC의 YAML은 거의 그대로**입니다.

## 복습 질문

먼저 답해 보고 펼쳐 보세요.

<details>
<summary>1. 스케줄러만 멈춘 상태에서 Deployment를 만들면 어디까지 진행될까? 이미 떠 있던 Pod는?</summary>

controller-manager는 정상이므로 ReplicaSet과 Pod 오브젝트까지 만들어집니다. 하지만 노드를 정해 줄 스케줄러가 없어 Pod는 `Pending`에 머뭅니다. 이미 실행 중인 Pod는 그 노드의 kubelet이 맡고 있으므로 계속 돌아갑니다. 스케줄러가 살아나면 밀린 Pod를 발견해 이어서 진행합니다.
</details>

<details>
<summary>2. Pod의 네트워크를 만드는 것은 kube-proxy일까?</summary>

아닙니다. 컨테이너 런타임이 CNI 플러그인을 불러 만듭니다. kube-proxy는 Service IP를 Pod IP로 바꾸는 규칙을 노드의 커널에 써 두는 일을 합니다. 지금의 모드에서는 패킷도 kube-proxy를 거치지 않습니다.
</details>

<details>
<summary>3. 다른 노드의 Pod로 IPIP를 써서 보낼 때, 겉과 속에는 각각 어떤 IP가 적힐까?</summary>

겉에는 보내는 노드와 받는 노드의 IP, 속에는 보내는 Pod와 받는 Pod의 IP가 적힙니다. 중간 네트워크는 겉만 보고 전달하고, 받는 노드가 겉을 벗긴 뒤 Pod에 넘깁니다.
</details>

<details>
<summary>4. RWO 볼륨을 쓰는 Deployment를 2개로 늘렸더니, 하나는 뜨고 하나는 ContainerCreating에서 멈췄다. 왜일까?</summary>

두 Pod가 서로 다른 노드에 배치됐을 가능성이 큽니다. RWO는 한 노드에서만 쓸 수 있어, 블록 스토리지라면 두 번째 노드에 볼륨이 연결되지 않습니다. 같은 노드라면 둘 다 뜹니다. 데이터를 함께 써야 하면 RWX를 지원하는 저장소를, Pod마다 따로 가져야 하면 StatefulSet을 씁니다.
</details>

<details>
<summary>5. 어젯밤 쫓겨난 Pod의 로그를 보려는데 kubectl logs로는 안 나온다. 무엇이 필요할까?</summary>

로그 파일은 노드에 있고, Pod가 쫓겨나면 함께 지워집니다. 노드 에이전트(DaemonSet)로 로그를 미리 노드 밖의 저장소(Loki, Elasticsearch 등)에 모아 둬야 합니다. 단, 앱이 stdout으로 로그를 내보내고 있어야 합니다.
</details>

<details>
<summary>6. CSI가 나오면서 저장소 회사와 사용자에게 무엇이 좋아졌을까?</summary>

저장소 회사는 쿠버네티스 코드를 고치지 않고 드라이버를 따로 만들고 업데이트할 수 있습니다. 사용자는 쿠버네티스 버전을 올리지 않아도 드라이버만 바꿀 수 있고, StorageClass에 드라이버 이름만 적으면 PVC를 만드는 방법은 어느 저장소든 같습니다.
</details>

## 참고 자료

강의 자료 「대세는 쿠버네티스」 섹션 8 Architecture(김태민, 인프런)를 바탕으로 했고, 아래 문서로 내용을 확인했습니다. 쿠버네티스 문서는 1.38 기준입니다. (확인일: 2026-12-28)

[^c124]: [Kubernetes – CHANGELOG 1.24: Dockershim Removed from kubelet](https://github.com/kubernetes/kubernetes/blob/master/CHANGELOG/CHANGELOG-1.24.md#dockershim-removed-from-kubelet) (kubenet 코드는 dockershim 안에 있었다: [1.23 소스](https://github.com/kubernetes/kubernetes/tree/release-1.23/pkg/kubelet/dockershim/network/kubenet))
[^c126]: [Kubernetes – CHANGELOG 1.26 (userspace proxy mode)](https://github.com/kubernetes/kubernetes/blob/master/CHANGELOG/CHANGELOG-1.26.md)
[^vip]: [Kubernetes – Virtual IPs and Service Proxies](https://kubernetes.io/docs/reference/networking/virtual-ips/)
[^voltypes]: [Kubernetes – Volume Types](https://kubernetes.io/docs/reference/storage/volume-types/)
[^promtail]: [Grafana Loki – Promtail agent](https://grafana.com/docs/loki/latest/send-data/promtail/)
[^components]: [Kubernetes – Kubernetes Components](https://kubernetes.io/docs/concepts/overview/components/)
[^arch]: [Kubernetes – Cluster Architecture](https://kubernetes.io/docs/concepts/architecture/)
[^watch]: [Kubernetes – API Concepts: Efficient detection of changes](https://kubernetes.io/docs/reference/using-api/api-concepts/#efficient-detection-of-changes)
[^scheduler]: [Kubernetes – Kubernetes Scheduler](https://kubernetes.io/docs/concepts/scheduling-eviction/kube-scheduler/)
[^criarch]: [containerd – Architecture of The CRI Plugin](https://github.com/containerd/containerd/blob/main/docs/cri/architecture.md)
[^cri]: [Kubernetes – Container Runtime Interface (CRI)](https://kubernetes.io/docs/concepts/containers/cri/)
[^static]: [Kubernetes – Create static Pods](https://kubernetes.io/docs/tasks/configure-pod-container/static-pod/)
[^kubeadm]: [Kubernetes – kubeadm Implementation details](https://kubernetes.io/docs/reference/setup-tools/kubeadm/implementation-details/)
[^svccidr]: [kubeadm 소스 – DefaultServicesSubnet](https://github.com/kubernetes/kubernetes/blob/master/cmd/kubeadm/app/apis/kubeadm/v1beta4/defaults.go)
[^apiserver]: [Kubernetes – kube-apiserver (`--service-cluster-ip-range`, `--event-ttl`)](https://kubernetes.io/docs/reference/command-line-tools-reference/kube-apiserver/)
[^rfc1918]: [RFC 1918 – Address Allocation for Private Internets](https://www.rfc-editor.org/rfc/rfc1918)
[^arin]: [ARIN RDAP – 20.96.0.0](https://rdap.arin.net/registry/ip/20.96.0.0)
[^crio]: [CRI-O – crio.conf (`drop_infra_ctr`)](https://github.com/cri-o/cri-o/blob/main/docs/crio.conf.5.md)
[^model]: [Kubernetes – Services, Load Balancing, and Networking](https://kubernetes.io/docs/concepts/services-networking/)
[^weave]: [GitHub – weaveworks/weave (archived)](https://github.com/weaveworks/weave)
[^kubenet]: [Kubernetes 1.23 문서 원문 – Network Plugins: kubenet](https://github.com/kubernetes/website/blob/release-1.23/content/en/docs/concepts/extend-kubernetes/compute-storage-net/network-plugins.md)
[^calicopath]: [Calico – The Calico data path](https://docs.tigera.io/calico/latest/reference/architecture/data-path)
[^ippool]: [Calico – IP pool](https://docs.tigera.io/calico/latest/reference/resources/ippool)
[^calicocr]: [Calico – custom-resources.yaml (Operator 설치 예시)](https://github.com/projectcalico/calico/blob/master/manifests/custom-resources.yaml)
[^calicoyaml]: [Calico – calico.yaml (매니페스트 설치)](https://github.com/projectcalico/calico/blob/master/manifests/calico.yaml)
[^overlay]: [Calico – Overlay networking](https://docs.tigera.io/calico/latest/networking/configuring/vxlan-ipip)
[^mtu]: [Calico – Configure MTU](https://docs.tigera.io/calico/latest/networking/configuring/mtu)
[^calicoctl]: [Calico – calicoctl node status](https://docs.tigera.io/calico/latest/reference/calicoctl/node/status)
[^dns]: [Kubernetes – Debugging DNS Resolution](https://kubernetes.io/docs/tasks/administer-cluster/dns-debugging-resolution/)
[^userspace]: [Kubernetes 1.23 문서 원문 – Service: User space proxy mode](https://github.com/kubernetes/website/blob/release-1.23/content/en/docs/concepts/services-networking/service.md)
[^ipvsblog]: [Kubernetes Blog – Scheduling the removal of the kube-proxy IPVS backend](https://kubernetes.io/blog/2026/11/16/ipvs-removal/)
[^nodeport]: [Kubernetes – Service: type NodePort](https://kubernetes.io/docs/concepts/services-networking/service/#type-nodeport)
[^sourceip]: [Kubernetes – Using Source IP](https://kubernetes.io/docs/tutorials/services/source-ip/)
[^volumes]: [Kubernetes – Volumes: Out-of-tree volume plugins](https://kubernetes.io/docs/concepts/storage/volumes/#out-of-tree-volume-plugins)
[^csideploy]: [Kubernetes CSI – Deploying CSI Driver on Kubernetes](https://kubernetes-csi.github.io/docs/deploying.html)
[^csisidecar]: [Kubernetes CSI – Sidecar Containers](https://kubernetes-csi.github.io/docs/sidecar-containers.html)
[^snapshot]: [Kubernetes – Volume Snapshots](https://kubernetes.io/docs/concepts/storage/volume-snapshots/)
[^longhorn]: [Longhorn 1.13.1 – Architecture and Concepts](https://longhorn.io/docs/1.13.1/concepts/)
[^openebs]: [GitHub – openebs/openebs](https://github.com/openebs/openebs)
[^lhrwx]: [Longhorn 1.13.1 – ReadWriteMany (RWX) Volume](https://longhorn.io/docs/1.13.1/nodes-and-volumes/volumes/rwx-volumes/)
[^access]: [Kubernetes – Persistent Volumes: Access Modes](https://kubernetes.io/docs/concepts/storage/persistent-volumes/#access-modes)
[^cosi]: [KEP-1979 – Object Storage Support (COSI)](https://www.kubernetes.dev/resources/keps/1979/)
[^sc]: [Kubernetes – Storage Classes: Volume binding mode](https://kubernetes.io/docs/concepts/storage/storage-classes/#volume-binding-mode)
[^logging]: [Kubernetes – Logging Architecture](https://kubernetes.io/docs/concepts/cluster-administration/logging/)
[^logpath]: [kubelet 소스 – BuildPodLogsDirectory, buildContainerLogsPath](https://github.com/kubernetes/kubernetes/blob/master/pkg/kubelet/kuberuntime/helpers.go)
[^loglink]: [kubelet 소스 – legacyLogSymlink](https://github.com/kubernetes/kubernetes/blob/master/pkg/kubelet/kuberuntime/legacy.go)
[^term]: [Kubernetes – Determine the Reason for Pod Failure](https://kubernetes.io/docs/tasks/debug/debug-application/determine-reason-pod-failure/)
[^metrics]: [Kubernetes – Resource metrics pipeline](https://kubernetes.io/docs/tasks/debug/debug-cluster/resource-metrics-pipeline/)
[^ms]: [GitHub – kubernetes-sigs/metrics-server](https://github.com/kubernetes-sigs/metrics-server)
[^sidecar]: [Kubernetes – Logging Architecture: Streaming sidecar container](https://kubernetes.io/docs/concepts/cluster-administration/logging/#streaming-sidecar-container), [Sidecar Containers](https://kubernetes.io/docs/concepts/workloads/pods/sidecar-containers/)
[^loki]: [Grafana Loki – Loki overview](https://grafana.com/docs/loki/latest/get-started/overview/)
[^prom]: [Prometheus – Overview](https://prometheus.io/docs/introduction/overview/)
[^fluent]: [Fluent Bit – Fluentd and Fluent Bit](https://docs.fluentbit.io/manual/about/fluentd-and-fluent-bit)
[^runtimes]: [Kubernetes – Container Runtimes: Enable IPv4 packet forwarding](https://kubernetes.io/docs/setup/production-environment/container-runtimes/)
