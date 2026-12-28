# 10. 마이크로서비스 설계 (Design Microservices)

> **한 줄 요약**: 앱을 업무 단위로 쪼개면 **따로 배포하고 따로 늘릴 수 있다.** 대신 함수 호출이 네트워크 통신으로 바뀌면서 생기는 문제를 부품으로 하나씩 메워야 한다.

강의는 마이크로서비스에 필요한 요소 12가지를 나열합니다. 이 문서는 같은 요소를 **"쪼갰더니 무엇이 곤란해져서 이걸 붙였나"** 순서로 다시 엮었습니다. 온라인 쇼핑몰의 주문·결제를 예로 듭니다. `➕ 보충` 표시는 강의 자료에 없어 공식 문서 등으로 덧붙인 내용입니다.

## 한눈에 보기

| 단계 | 곤란한 점 | 붙이는 것 | 새로 생기는 고민 |
|:---:|---|---|---|
| 1 | 작은 수정에도 앱 전체를 배포한다 | 서비스와 DB 나누기 | 클라이언트는 어디로 요청하나 |
| 2 | 서비스마다 주소가 다르다 | API 게이트웨이 | 게이트웨이가 죽으면 다 막힌다 |
| 3 | 서버 주소가 계속 바뀐다 | 서비스 디스커버리 + 로드 밸런서 | 상대가 느리거나 죽어 있으면 |
| 4 | 한 서비스의 장애가 번진다 | ➕ 타임아웃, 재시도, 서킷 브레이커 | 꼭 기다려야 하는 일인가 |
| 5 | 응답을 기다릴 필요 없는 일도 기다린다 | 메시지 브로커 | 중복 처리, 늦은 반영 |
| 6 | 여러 DB를 한 트랜잭션으로 묶기 어렵다 | ➕ 사가(Saga) | 중간 상태가 보인다 |
| 7 | 내부 통신도 믿을 수 없다 | 인증·인가, 서비스 메시 | 운영할 것이 늘어난다 |
| 8 | 설정이 서비스마다 흩어진다 | 설정 관리 | 바뀐 값이 언제 반영되나 |
| 9 | 어디서 느린지 모른다 | 지표, 로그, 분산 추적 | 추적 정보를 계속 넘겨야 한다 |
| 10 | 배포할 것이 많다 | CI/CD | – |

이 순서는 이해를 돕기 위한 것입니다. 실제로는 필요한 것부터 붙입니다.

---

## 왜 쪼갤까

모든 기능이 앱 하나에 들어 있는 구조를 **모놀리스(monolith)** 라고 합니다.

![주문, 결제, 추천이 한 앱과 한 DB에 있는 모놀리스](images/10/01-monolith.png)

단순해서 시작하기 좋지만, 커지면 두 가지가 불편합니다.[^fowler]

- **배포가 묶인다**: 추천 문구 하나만 고쳐도 앱 전체를 다시 빌드하고 배포합니다.
- **확장이 묶인다**: 추천만 바쁜데 앱 전체를 늘려야 합니다.

**마이크로서비스**는 핵심 업무 하나를 맡아 독립적으로 운영되는 작은 서비스입니다. 강의가 든 예는 다음과 같습니다.

| 분야 | 강의가 꼽은 이유 |
|---|---|
| 이커머스 | 많은 트래픽과 거래, 여러 결제사·외부 서비스 연동 |
| 스트리밍 | 대용량 데이터, 실시간 처리, 높은 가용성 |
| 소셜 미디어 | 수백만 사용자, 방대한 데이터, 잦은 새 기능 배포 |

Netflix는 클라우드로 옮기면서 모놀리스를 수백 개의 마이크로서비스로 바꿨다고 밝혔습니다. 이 이전에는 7년이 걸렸습니다.[^netflix]

> ➕ **보충: 처음부터 쪼개야 할까?** 트래픽이 많다고 꼭 쪼개야 하는 것은 아닙니다. 모놀리스도 로드 밸런서 뒤에 여러 대를 둘 수 있습니다.[^fowler] Martin Fowler는 성공 사례 대부분이 **커진 모놀리스를 나눈 경우**였다고 관찰했습니다. 처음에는 서비스 경계를 바르게 긋기 어렵기 때문입니다.[^monofirst] 2015년에 쓴 개인 의견이지만, 지금도 새 프로젝트에서 던져 볼 질문입니다.

## 1단계. 서비스와 DB 나누기

**문제**: 앱만 나누고 DB 테이블을 함께 쓰면, 결제팀이 컬럼 이름을 바꿀 때 주문 서비스가 깨집니다. 배포가 다시 묶입니다.
**해결**: 서비스마다 자기 데이터를 갖고, 남의 데이터는 **API로만** 요청합니다.[^dbper]

![주문 서비스는 결제 DB를 직접 읽지 않고 결제 서비스의 API를 호출하는 구조](images/10/02-split.png)

- 서비스마다 알맞은 DB를 고를 수 있습니다. 예) 주문은 관계형 DB, 상품 검색은 검색 엔진
- DB **서버**를 꼭 따로 둬야 하는 것은 아닙니다. 같은 서버를 써도 스키마와 테이블을 공유하지 않으면 됩니다.[^azdata]

> **강의와 다르게 쓴 점**: 강의는 자기 DB를 가지면 데이터 무결성(integrity) 유지에 도움이 된다고 합니다. 이는 **서비스 하나 안에서** 맞는 말입니다. 여러 서비스에 걸친 데이터를 맞추는 일은 오히려 어려워집니다.[^azdata] 6단계에서 다룹니다.

## 2단계. API 게이트웨이로 입구 하나 만들기

**문제**: 앱 화면 하나에 주문, 상품, 회원 정보가 필요합니다. 클라이언트가 모든 서비스의 주소를 알아야 하고, 서비스마다 인증을 따로 만들어야 합니다.
**해결**: 입구를 하나 두고, 경로를 보고 알맞은 서비스로 보냅니다. 건물 안내 데스크와 비슷합니다.

![API 게이트웨이가 경로에 따라 서비스로 요청을 보내는 구조](images/10/03-gateway.png)

인증, TLS 처리, 요청 제한처럼 공통으로 필요한 일도 여기서 맡을 수 있습니다.[^azgw] 요청 제한은 [5. 처리율 제한기](5_Design_a_rate_limiter.md)에서 다룹니다.

> ➕ **보충**
> - "단일 진입점"은 **주소가 하나**라는 뜻이지 서버가 한 대라는 뜻이 아닙니다. 한 대만 두면 SPOF(단일 장애점)가 됩니다.
> - 주문 할인 계산 같은 업무 로직은 넣지 않는 편이 좋습니다. 모든 팀이 게이트웨이를 고치게 되어 배포가 다시 묶입니다.

## 3단계. 바뀌는 주소 찾기 (디스커버리와 로드 밸런서)

**문제**: 결제 서버는 배포하거나 늘리고 줄일 때마다 IP가 바뀝니다. 주소를 코드에 적어 둘 수 없습니다.
**해결**: 세 가지가 함께 일합니다.

| 부품 | 하는 일 | 비유 |
|---|---|---|
| 서비스 레지스트리 | 지금 살아 있는 인스턴스와 주소를 기록 | 전화번호부 |
| 서비스 디스커버리 | 이름으로 주소를 찾는 과정 | 전화번호부에서 찾기 |
| 로드 밸런서 | 여러 인스턴스 중 하나로 요청을 나눔 | 상담원 연결 |

쿠버네티스는 이 셋을 기본으로 제공합니다. **Pod**는 앱이 실행되는 단위(여기서는 결제 서버 한 대)이고, **Service**는 그 Pod들을 묶는 고정된 이름입니다.

![이름으로 가상 IP를 받고 Service가 정상 Pod 하나로 보내는 흐름](images/10/04-discovery.png)

1. 주문 서비스가 `payment`라는 이름을 DNS에 묻습니다.
2. 일반적인 Service라면 바뀌지 않는 가상 IP(cluster IP)를 받습니다.[^k8sdns]
3. 그 IP로 보내면 정상 Pod 중 하나로 전달됩니다. 목록은 쿠버네티스가 **EndpointSlice**에 계속 갱신합니다.[^k8ssvc]

준비 확인(readiness probe)에 실패한 Pod는 목록에서 빠져 요청을 받지 않습니다.[^k8sprobe]

> ➕ **보충**
> - 로드 밸런서가 늘 "똑같이" 나누는 것은 아닙니다. 예를 들어 kube-proxy의 iptables 모드는 Pod를 무작위로 고릅니다.[^k8svip]
> - 쿠버네티스를 쓰지 않는 방식도 있습니다. Netflix **Eureka**에서는 인스턴스가 스스로 등록하고 30초마다 신호를 보냅니다. 신호가 끊기면 약 90초 뒤 목록에서 빠지고, 클라이언트가 목록을 받아 직접 고릅니다.[^eureka]

### 게이트웨이와 로드 밸런서는 무엇이 다른가

| | API 게이트웨이 | 로드 밸런서 |
|---|---|---|
| 답하는 질문 | **어느 서비스**로 보낼까 | 그 서비스의 **어느 인스턴스**로 보낼까 |
| 예 | `/orders`는 주문 서비스로 | 주문 서버 3대 중 2번으로 |

제품에 따라 두 기능을 함께 가진 것도 많습니다. 역할로 구분하면 됩니다.

## 4단계. ➕ 보충: 장애가 번지지 않게 막기

**문제**: 결제 서비스가 느려지면 기다리는 주문 서비스의 스레드도 묶입니다. 그러면 주문을 부르는 쪽까지 느려집니다. 이렇게 번지는 것을 **연쇄 장애(cascading failure)** 라고 합니다.

| 방법 | 하는 일 | 주의할 점 |
|---|---|---|
| 타임아웃 | 정한 시간까지만 기다린다 | 너무 짧으면 정상 요청도 실패한다 |
| 재시도 | 일시적 오류면 간격을 늘려 가며 다시 부른다 | 결제가 두 번 될 수 있으므로 **멱등**해야 한다[^azretry] |
| 서킷 브레이커 | 실패가 많으면 한동안 부르지 않고 바로 실패시킨다 | 실패했을 때 무엇을 보여 줄지 정해야 한다 |

**멱등(idempotent)** 은 같은 요청을 여러 번 처리해도 결과가 한 번 처리한 것과 같다는 뜻입니다. 결제라면 주문번호로 이미 처리했는지 확인합니다.

서킷 브레이커는 집의 누전 차단기와 비슷합니다. **닫힘이 정상**, 열림이 차단입니다.[^azcb]

![닫힘, 열림, 반열림을 오가는 서킷 브레이커 상태](images/10/05-circuit-breaker.png)

## 5단계. 메시지 브로커로 기다리지 않기

**문제**: 주문이 끝나면 알림, 추천, 배송에도 알려야 합니다. 차례로 부르면 응답이 느려지고, 알림 서비스가 죽으면 주문까지 실패합니다.
**해결**: "주문 42가 생성됨"이라는 **이벤트**를 브로커에 남기고 바로 응답합니다. 필요한 서비스가 각자 가져갑니다.

![주문 이벤트를 브로커에 넣고 여러 서비스가 각자 가져가는 구조](images/10/06-broker.png)

- 주문 서비스는 누가 이벤트를 쓰는지 몰라도 됩니다. 포인트 서비스가 새로 생겨도 주문 코드는 그대로입니다. 이것이 **결합도를 낮춘다(decoupling)** 는 말입니다.
- 대표 제품은 Kafka와 RabbitMQ입니다.

| | 동기 호출 (API) | 비동기 메시지 |
|---|---|---|
| 어울리는 일 | 지금 답이 있어야 진행되는 일 | 나중에 처리해도 되는 일 |
| 예 | 상품 가격 조회 | 주문 확인 메일 |
| 상대가 죽으면 | 바로 영향을 받는다 | 브로커에 쌓였다가 나중에 처리된다 |
| 어려운 점 | 장애가 번진다 | 늦게 반영되고, 흐름을 따라가기 어렵다 |

> ➕ **보충**
> - Kafka는 기본적으로 **최소 한 번(at-least-once)** 전달합니다.[^kafka] 같은 메시지가 두 번 올 수 있으므로 받는 쪽도 멱등해야 합니다.
> - 브로커가 죽으면 이벤트를 보낼 수 없습니다. 브로커도 여러 대로 구성합니다.

## 6단계. ➕ 보충: 여러 서비스에 걸친 데이터 맞추기

**문제**: 모놀리스에서는 주문, 결제, 재고를 DB 트랜잭션 하나로 묶어, 실패하면 모두 되돌릴 수 있었습니다. DB가 나뉘면 그렇게 하기 어렵습니다.
**해결**: **사가(Saga)** 는 각 서비스가 자기 트랜잭션을 차례로 끝내고, 중간에 실패하면 앞에서 한 일을 **취소하는 작업**(보상 트랜잭션)을 실행합니다.[^azsaga]

![재고 차감에 실패하자 결제를 환불하고 주문을 취소하는 순서](images/10/07-saga.png)

롤백과는 다릅니다. 결제는 실제로 일어났고, 그 뒤에 환불이 **하나 더** 일어난 것입니다. 그래서 "결제는 됐지만 주문은 대기 중"인 중간 상태가 잠깐 보일 수 있고, 보상 자체가 실패할 때도 대비해야 합니다.

### DB 저장과 이벤트 발행을 함께 하려면

주문은 DB에 저장했는데 이벤트를 보내기 직전에 서버가 죽으면, 배송 서비스는 주문을 영영 모릅니다. **아웃박스(Outbox)** 패턴은 이벤트를 주문과 **같은 DB 트랜잭션으로** 별도 테이블에 저장하고, 다른 프로세스가 그 테이블을 읽어 브로커로 보냅니다. 이때도 중복 발행은 생길 수 있어 받는 쪽의 멱등 처리가 필요합니다.[^outbox]

## 7단계. 보안과 서비스 메시

**문제**: 내부 네트워크에 있다고 모두 믿으면, 서비스 하나가 뚫렸을 때 전부 위험해집니다.
**해결**: **허가된 사용자와 서비스만** 접근하게 합니다. 누구를 확인하는지에 따라 방법이 다릅니다.

| 확인할 것 | 쓰는 것 | 한 줄 설명 |
|---|---|---|
| 앱이 사용자 대신 접근해도 되나 | OAuth 2.0 | 제한된 접근 권한을 넘겨주는 틀[^oauth] |
| 이 토큰의 내용이 진짜인가 | JWT | 서명 등으로 위조를 막을 수 있는 토큰 **형식**[^jwt] |
| 상대 서비스가 진짜인가 | mTLS | 양쪽이 서로 인증서를 확인하고 암호화 |
| 쿠버네티스 자원을 만져도 되나 | ➕ RBAC (RoleBinding) | 쿠버네티스 **API** 권한 관리[^rbac] |

> ➕ **보충**
> - OAuth 2.0은 권한 위임이 목적입니다. "누가 로그인했는가"는 그 위에 얹은 **OpenID Connect**가 다룹니다.[^oidc]
> - 흔히 쓰는 서명된 JWT는 암호화된 것이 아니라 **누구나 내용을 읽을 수 있습니다.** 비밀번호 같은 민감한 정보는 넣지 않습니다.

### 서비스 메시: 통신 기능을 코드 밖으로

mTLS, 재시도, 지표 수집을 서비스마다 구현하면 언어별로 반복해서 만들어야 합니다. **서비스 메시**는 이 일을 앱 밖의 프록시에 맡깁니다.

![앱 옆의 프록시끼리 암호화해 통신하고 컨트롤 플레인이 규칙을 배포하는 구조](images/10/08-mesh.png)

앱은 평소처럼 호출하고, 실제 통신은 프록시끼리 합니다. 대표 제품 Istio는 트래픽 관리, 서비스 간 인증, 모니터링을 **코드 수정이 거의 없거나 아예 없이** 제공한다고 설명합니다.[^istio]

> ➕ **보충**
> - 그림은 Pod마다 프록시를 붙이는 **사이드카** 방식입니다. Istio에는 노드마다 프록시를 하나 두는 **ambient** 방식도 있습니다.[^istiomode]
> - 프록시를 거치는 만큼 자원과 지연이 늘고, 운영할 것도 많아집니다. 서비스가 몇 개뿐이라면 라이브러리로 충분할 수 있습니다.

## 8단계. 설정을 한곳에서 관리하기

**문제**: DB 주소나 기능 스위치가 서비스마다 흩어져 있으면 바꾸기 어렵고, 개발·운영 환경의 값이 어긋납니다.
**해결**: 설정을 코드에서 떼어 중앙에서 관리합니다. 쿠버네티스에서는 두 가지를 씁니다.

| | ConfigMap | Secret |
|---|---|---|
| 담는 것 | 비밀이 아닌 설정 | 비밀번호, 토큰 |
| 주의할 점 | 암호화하지 않는다[^k8scm] | **기본 설정으로는 etcd에 암호화 없이 저장**된다. base64는 암호화가 아니다[^k8ssec] |

> **기존 노트에서 바로잡은 점**: etcd가 설정 관리를 직접 하는 것은 아닙니다. etcd는 쿠버네티스 API의 **모든 데이터를 저장하는 DB**이고,[^k8scomp] 앱 설정은 ConfigMap과 Secret으로 다룹니다.

> ➕ **보충: 값을 바꾸면 바로 반영될까?** ConfigMap을 **파일(볼륨)** 로 연결하면 잠시 뒤 파일이 바뀝니다(`subPath`로 연결한 경우는 제외). 앱도 그 파일을 다시 읽어야 합니다. **환경 변수**로 넣었다면 Pod를 다시 시작해야 합니다.[^k8scm]

재시작 없이 설정을 퍼뜨리는 방법은 [6. 동적 설정](6_Design_dynamic_configuration.md)에서 자세히 다룹니다.

## 9단계. 어디가 문제인지 찾기

**문제**: 주문이 느리다는 신고가 왔는데, 요청 하나가 서비스 네 곳을 거칩니다.
**해결**: 세 가지 기록을 함께 봅니다.

| | 답하는 질문 | 예 | 도구 예 |
|---|---|---|---|
| 지표 (metric) | 지금 이상이 **있나** | 결제 오류율 5% | Prometheus(수집), Grafana(화면) |
| 분산 추적 (trace) | **어느 서비스**에서 느린가 | 결제에서 700ms | Jaeger, Grafana Tempo |
| 로그 (log) | **무슨 일**이 있었나 | `카드사 응답 시간 초과` | Splunk, Grafana Loki |

**분산 추적**은 요청마다 추적 ID를 붙이고, 각 서비스에서 걸린 시간을 기록합니다. 기록 한 조각을 **스팬(span)** 이라고 합니다. 아래는 설명용 숫자입니다.

![요청 하나가 거친 서비스별 소요 시간](images/10/09-tracing.png)

주문 서비스의 850ms에는 재고와 결제를 기다린 시간이 들어 있습니다. 그래서 가장 큰 숫자가 아니라 **가장 안쪽에서 시간을 많이 쓴 곳**을 찾습니다. 여기서는 결제입니다.

> **강의에 덧붙일 점**: 강의는 서비스 메시가 코드 변경 없이 관측 가능성(observability)을 준다고 합니다. 지표는 대체로 그렇지만 **분산 추적은 예외가 있습니다.** 프록시는 들어온 요청과 나간 요청이 같은 흐름인지 알 수 없습니다. Istio도 앱이 받은 추적 헤더를 다음 요청에 **그대로 넘겨야** 하나의 추적으로 이어진다고 안내합니다.[^istiotrace] 이 헤더의 표준이 W3C의 `traceparent`이고,[^w3c] OpenTelemetry 같은 라이브러리가 전달을 도와줍니다.[^otel]

## 10단계. CI/CD로 자주, 안전하게 배포하기

**문제**: 서비스가 수십 개면 손으로 빌드하고 배포할 수 없습니다. 따로 배포하려고 쪼갰는데 배포가 어려우면 의미가 없습니다.
**해결**: 코드를 올리면 자동으로 진행되게 합니다.

`코드 변경 → 빌드 → 테스트 → 배포 → 지표 확인 → (이상하면) 되돌리기`

- **CI**(지속적 통합): 변경을 자주 합치고 자동으로 빌드·테스트합니다. 예) Jenkins
- **CD**(지속적 전달·배포): 검증된 결과물을 자동으로 내보냅니다. 예) Spinnaker[^spin]

> ➕ **보충**: 서비스마다 배포 시점이 다르므로 **옛 버전과 새 버전이 함께 떠 있는 시간**이 생깁니다. API 필드를 바로 지우지 말고, 새 필드를 추가하고 → 쓰는 쪽을 모두 옮긴 뒤 → 옛 필드를 지우는 순서가 안전합니다.

---

## 쿠버네티스가 다 해 주나?

강의는 12가지 요소를 쿠버네티스와 "거의 같다(≈)"고 표시합니다. 큰 그림으로는 맞지만, **기본 제공되는 것과 따로 설치하는 것**은 구분해야 합니다. 쿠버네티스 문서도 메시지 버스 같은 미들웨어, CI/CD, 정해진 로그·모니터링 도구를 제공하지 않는다고 밝힙니다.[^k8sover]

| 요소 | 쿠버네티스 기본 제공 | 따로 준비할 것 |
|---|---|---|
| 디스커버리, 내부 로드 밸런싱 | Service와 DNS | – |
| 설정 관리 | ConfigMap, Secret | 암호화, 외부 비밀 저장소 |
| API 게이트웨이 | 규칙을 적는 API만 (Ingress 등) | 실제로 처리할 **컨트롤러** |
| 보안 | RBAC(쿠버네티스 API 권한) | 사용자 인증, mTLS |
| 서비스 메시 | ✗ | Istio 등 |
| 지표·로그·추적 | 일부 연동만 | Prometheus, Loki, Jaeger 등 |
| 메시지 브로커, DB | ✗ (위에서 실행할 수는 있음) | Kafka, MySQL 등 |
| CI/CD | ✗ | Jenkins, Spinnaker 등 |

> ➕ **보충**: Ingress API는 더 이상 새 기능이 추가되지 않습니다. 쿠버네티스 프로젝트는 후속인 **Gateway API**를 권합니다.[^k8sing] 이름은 비슷하지만 "API 게이트웨이" 제품이 아니라 트래픽 규칙을 적는 표준입니다.

## 헷갈리기 쉬운 점

| 헷갈리는 짝 | 구분 |
|---|---|
| API 게이트웨이 vs 서비스 메시 | 주로 **밖에서 안으로** 들어오는 요청 vs **안의 서비스끼리** 주고받는 요청 |
| 인증 vs 인가 | **누구인지** 확인 vs **해도 되는지** 확인 |
| 레지스트리 vs 디스커버리 | 주소 **목록** vs 목록에서 **찾는 과정** |
| 쿠버네티스 Service vs 마이크로서비스 | Pod 묶음에 붙인 **고정 이름** vs 업무를 맡은 **앱** |
| 모니터링 vs 분산 추적 | 전체의 상태 vs 요청 **하나의 경로** |
| 서비스 분리 vs [샤딩](1_Scale_from_zero_to_millions_of_users.md#9단계-샤딩으로-db-나누기) | **업무별로** 나눔 vs **같은 종류의 데이터를** 여러 DB에 나눔 |

## 완성된 그림

![게이트웨이, 서비스, 전용 DB, 메시지 브로커를 합친 전체 구조](images/10/10-overview.png)

설정 관리, 지표·로그·추적, CI/CD는 모든 서비스에 걸쳐 있어 그림에서 뺐습니다. DB와 브로커는 클러스터 안에 둘 수도 있습니다.

## 복습 질문

먼저 답해 보고 펼쳐 보세요.

<details>
<summary>1. 서비스를 나눴는데 DB 테이블은 함께 쓴다. 무엇이 문제일까?</summary>

한 팀이 테이블 구조를 바꾸면 그 테이블을 쓰는 다른 서비스가 깨집니다. 변경과 배포를 함께 맞춰야 하므로, 나눈 가장 큰 이유인 독립 배포를 잃습니다.
</details>

<details>
<summary>2. 결제 서버의 IP가 배포할 때마다 바뀐다. 주문 서비스는 어떻게 찾아갈까?</summary>

IP 대신 서비스 이름으로 부릅니다. 쿠버네티스라면 DNS가 Service의 고정 가상 IP를 알려 주고, 그 뒤에서 정상 Pod 하나로 전달합니다. Pod 목록은 쿠버네티스가 갱신합니다.
</details>

<details>
<summary>3. 결제 호출이 타임아웃됐다. 바로 재시도해도 될까?</summary>

타임아웃은 "실패"가 아니라 "결과를 모름"입니다. 결제는 됐는데 응답만 못 받았을 수 있습니다. 주문번호 같은 키로 중복을 막을 수 있을 때만 재시도합니다. 실패가 계속되면 서킷 브레이커로 호출을 잠시 멈춥니다.
</details>

<details>
<summary>4. 결제까지 끝났는데 재고가 없다. DB가 나뉜 상태에서 어떻게 되돌릴까?</summary>

DB 롤백으로 한 번에 되돌릴 수 없으므로, 환불과 주문 취소라는 보상 작업을 실행합니다(사가). 잠깐 중간 상태가 보일 수 있으니 주문을 "대기"로 두고, 보상이 실패할 때의 재시도도 준비합니다.
</details>

<details>
<summary>5. 서비스 메시를 설치했는데 추적이 서비스마다 끊겨 보인다. 왜 그럴까?</summary>

앱이 받은 추적 헤더를 다음 요청에 넘기지 않았을 가능성이 큽니다. 프록시는 구간 기록을 만들 수 있지만, 그 기록들이 같은 요청이라는 정보는 앱이 이어 줘야 합니다.
</details>

<details>
<summary>6. 개발자 다섯 명이 새 서비스를 시작한다. 마이크로서비스로 해야 할까?</summary>

대체로 모듈을 잘 나눈 모놀리스로 시작하는 편이 낫습니다. 배포할 때 서로 기다리는 일이 잦거나, 특정 기능만 따로 늘려야 할 때 그 부분부터 떼어 냅니다. 이 문서의 부품을 모두 운영할 사람이 있는지도 따져 봐야 합니다.
</details>

## 참고 자료

강의 자료 「Design Microservices」를 바탕으로 했고, 아래 문서로 내용을 확인했습니다. (확인일: 2026-12-28)

[^fowler]: [Martin Fowler, James Lewis – Microservices](https://martinfowler.com/articles/microservices.html)
[^monofirst]: [Martin Fowler – MonolithFirst](https://martinfowler.com/bliki/MonolithFirst.html)
[^netflix]: [Netflix – Completing the Netflix Cloud Migration](https://about.netflix.com/en/news/completing-the-netflix-cloud-migration)
[^dbper]: [microservices.io – Database per service](https://microservices.io/patterns/data/database-per-service.html)
[^azdata]: [Azure Architecture Center – Data considerations for microservices](https://learn.microsoft.com/en-us/azure/architecture/microservices/design/data-considerations)
[^azgw]: [Azure Architecture Center – API gateways in microservices](https://learn.microsoft.com/en-us/azure/architecture/microservices/design/gateway)
[^k8sdns]: [Kubernetes – DNS for Services and Pods](https://kubernetes.io/docs/concepts/services-networking/dns-pod-service/)
[^k8ssvc]: [Kubernetes – Service](https://kubernetes.io/docs/concepts/services-networking/service/)
[^k8sprobe]: [Kubernetes – Liveness, Readiness, and Startup Probes](https://kubernetes.io/docs/concepts/configuration/liveness-readiness-startup-probes/)
[^k8svip]: [Kubernetes – Virtual IPs and Service Proxies](https://kubernetes.io/docs/reference/networking/virtual-ips/)
[^eureka]: [Netflix Eureka Wiki – Eureka at a glance](https://github.com/Netflix/eureka/wiki/Eureka-at-a-glance)
[^azretry]: [Azure Architecture Center – Retry pattern](https://learn.microsoft.com/en-us/azure/architecture/patterns/retry)
[^azcb]: [Azure Architecture Center – Circuit Breaker pattern](https://learn.microsoft.com/en-us/azure/architecture/patterns/circuit-breaker)
[^kafka]: [Apache Kafka 4.1 – Design (Message Delivery Semantics)](https://kafka.apache.org/41/design/design/)
[^azsaga]: [Azure Architecture Center – Saga pattern](https://learn.microsoft.com/en-us/azure/architecture/patterns/saga)
[^outbox]: [microservices.io – Transactional outbox](https://microservices.io/patterns/data/transactional-outbox.html)
[^oauth]: [RFC 6749 – The OAuth 2.0 Authorization Framework](https://www.rfc-editor.org/rfc/rfc6749)
[^jwt]: [RFC 7519 – JSON Web Token (JWT)](https://www.rfc-editor.org/rfc/rfc7519)
[^oidc]: [OpenID Connect Core 1.0](https://openid.net/specs/openid-connect-core-1_0.html)
[^rbac]: [Kubernetes – Using RBAC Authorization](https://kubernetes.io/docs/reference/access-authn-authz/rbac/)
[^istio]: [Istio – What is Istio?](https://istio.io/latest/docs/overview/what-is-istio/)
[^istiomode]: [Istio – Sidecar or ambient?](https://istio.io/latest/docs/overview/dataplane-modes/)
[^k8scm]: [Kubernetes – ConfigMaps](https://kubernetes.io/docs/concepts/configuration/configmap/)
[^k8ssec]: [Kubernetes – Secrets](https://kubernetes.io/docs/concepts/configuration/secret/)
[^k8scomp]: [Kubernetes – Components](https://kubernetes.io/docs/concepts/overview/components/)
[^istiotrace]: [Istio – Distributed Tracing Overview](https://istio.io/latest/docs/tasks/observability/distributed-tracing/overview/)
[^w3c]: [W3C – Trace Context](https://www.w3.org/TR/trace-context/)
[^otel]: [OpenTelemetry – Context propagation](https://opentelemetry.io/docs/concepts/context-propagation/)
[^spin]: [Spinnaker – Concepts](https://spinnaker.io/docs/concepts/)
[^k8sover]: [Kubernetes – Overview](https://kubernetes.io/docs/concepts/overview/)
[^k8sing]: [Kubernetes – Ingress](https://kubernetes.io/docs/concepts/services-networking/ingress/)
