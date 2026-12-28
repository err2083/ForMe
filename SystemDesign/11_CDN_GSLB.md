# 11. CDN과 GSLB (Global Server Load Balancing)

> **한 줄 요약**: 누구에게나 같은 파일은 **CDN이 가까운 곳에 복사해 두고**, 사람마다 다른 API 요청은 **GSLB가 알맞은 지역의 서버로 안내한다.** 인터넷이 아예 끊기는 현장은 **로컬 서버**가 맡는다.

이 장은 전 세계 건설 현장에서 쓰는 급여명세서 시스템을 예로 듭니다. `➕ 보충` 표시는 강의 자료에 없어 공식 문서 등으로 덧붙인 내용입니다.

## 한눈에 보기

| 단계 | 막힌 문제 | 해결 | 새로 생기는 고민 |
|:---:|---|---|---|
| 1 | 화면 파일을 미국에서 받아 느리다 | CDN | 파일이 바뀌면 옛 파일이 남는다 |
| 2 | 도메인은 하나인데 가까운 서버로 가야 한다 | Anycast, GeoDNS | "가깝다"의 기준이 거리와 다르다 |
| 3 | 죽은 서버의 주소도 그대로 알려 준다 | GSLB | 전환이 즉시 되지는 않는다 (TTL) |
| 4 | 현장의 인터넷 자체가 끊긴다 | 현장 로컬 서버 | 밀린 데이터를 중복 없이 보내기 |
| 5 | DB가 지역마다 나뉘어 있다 | 데이터 종류별 동기화 방향 | 양쪽에서 고치면 충돌 |
| 6 | 큰 파일이 느린 회선을 다 차지한다 | 나눠 보내기, 속도 제한 | 중간에 끊긴 파일 |
| 7 | 회선이 느리고 자주 유실된다 | 적게, 모아서, 비동기로 | – |

## 요구사항

| 구분 | 내용 |
|---|---|
| 목적 | 전 세계 건설 현장에서 쓰는 급여명세서 시스템 |
| 개발 | 미국 본사에서 개발하고 모든 현장이 같은 로직을 쓴다 |
| DB | 현장마다 자기 데이터를 따로 관리한다 |
| 네트워크 | 매우 느리거나 자주 끊긴다. 지연 최대 2,000ms, 패킷 손실 최대 20% |
| 가용성 | **미국 본사에 접속할 수 없어도 동작해야 한다** |
| 인프라 | 정적 파일은 외부 CDN을 쓸 수 있다. 현장마다 로컬 서버가 필요하다 |
| 집계 | 통계는 본사로 모은다 |
| 도메인 | 모든 현장이 `https://constsite.com`을 쓴다 |

> **용어 주의**: 강의 그림은 북미, 유럽·아프리카, 아시아를 각각 AZ(가용 영역)라고 부릅니다. AWS 기준으로는 **리전(Region)** 이 맞습니다. AZ는 한 리전 **안에** 있는, 서로 격리된 위치입니다.[^az] 이 문서는 "지역"이라고 쓰고, 데이터센터는 DC로 줄여 씁니다.

### 먼저 요청을 두 종류로 나누기

페이지 하나를 열어도 성격이 다른 요청이 섞여 있습니다.

![정적 파일은 CDN으로, API 요청은 GSLB로 나뉘는 구조](images/11/01-three-requests.png)

정적 파일은 복사해 두면 됩니다. API 결과는 사람마다 다르고 지역 DB를 읽어야 하므로 복사만으로는 해결되지 않습니다. **이 구분이 이 장 전체의 뼈대입니다.**

---

## 1단계. CDN으로 정적 파일 가까이 두기

**문제**: 앱은 미국에 배포되어 있습니다. 아시아 현장은 `ui.js` 하나를 받으려고 태평양을 건너야 합니다.
**해결**: 전 세계에 있는 CDN의 **엣지 서버**가 파일을 저장해 두고 대신 보냅니다. 원래 파일이 있는 서버는 **원본(origin) 서버**라고 합니다.

![DNS로 가까운 엣지를 찾고, 없을 때만 원본에서 가져오는 순서](images/11/02-cdn-flow.png)

배포는 이렇게 이어집니다.

1. 앱을 빌드해 정적 파일을 만들고 원본 서버에 올린다.
2. 도메인의 DNS가 CDN을 가리키게 설정한다.
3. 사용자가 요청하면 엣지가 응답하고, 없는 파일만 원본에서 가져온다.

보통은 파일을 올리는 순간 전 세계로 퍼지는 것이 아니라, **그 엣지에 첫 요청이 왔을 때** 복사됩니다.

> ➕ **보충**: CloudFront는 엣지와 원본 사이에 더 큰 중간 캐시(regional edge cache)를 하나 더 둡니다. 엣지에서 밀려난 파일도 여기 남아 있으면 원본까지 가지 않습니다.[^cfhow]

**새 고민: 파일이 바뀌면?** 새 버전을 배포해도 엣지에는 옛 `ui.js`가 남아 있을 수 있습니다.

> ➕ **보충**: 흔히 두 가지를 다르게 다룹니다.[^mdncache]
> - `ui.3f9a.js`처럼 **이름에 버전이나 해시를 넣은 파일**: 내용이 바뀌면 이름도 바뀌므로 오래 캐시한다.
> - `index.html`: 이름이 고정이므로 `Cache-Control: no-cache`로 **쓰기 전에 바뀌었는지 확인**하게 한다. `no-cache`는 "저장 금지"가 아니다. 저장 금지는 `no-store`다.

## 2단계. 같은 도메인으로 가까운 서버 찾기

**문제**: 모두 `constsite.com`을 입력하는데 어떻게 서로 다른 엣지로 갈까요?
**해결**: 방법은 두 가지입니다. **IP는 같게 두고 길을 다르게** 하거나, **IP를 다르게 알려 줍니다.**

### 방법 A. Anycast: 같은 IP, 다른 길

여러 곳의 서버가 **같은 IP**를 씁니다. 인터넷 라우터들이 **BGP**(통신망끼리 "이 IP는 이쪽으로 오면 된다"를 주고받는 규약)로 길을 골라 그중 한 곳에 보냅니다.

![같은 IP로 보내도 BGP 경로에 따라 다른 엣지에 도착하는 구조](images/11/03-anycast.png)

> **강의와 다르게 쓴 부분**: 강의는 "물리적으로 가장 가까운 서버"로 간다고 하지만 정확하지 않습니다. BGP는 거리가 아니라 **통신사의 경로 정책과 망 구조**로 길을 고릅니다. 대개 가까운 곳으로 가지만, Cloudflare도 지리적으로 가장 가까운 곳이 아닐 수 있다고 안내합니다.[^cfgeo] RFC 4786도 망에서 가깝다고 꼭 응답이 빠른 것은 아니라고 설명합니다.[^rfc4786]

### 방법 B. GeoDNS: 위치마다 다른 IP

DNS가 질문한 쪽의 위치를 보고 **서로 다른 IP**를 알려 줍니다.

![미국과 한국 사용자에게 서로 다른 IP를 답하는 순서](images/11/04-geodns.png)

> **강의와 다르게 쓴 부분**: 강의는 "사용자의 IP를 기준으로" 고른다고 합니다. 실제로 DNS 서버에 질문하는 것은 사용자의 PC가 아니라 **로컬 DNS**(통신사나 회사의 DNS 리졸버)입니다. 그래서 기본적으로는 로컬 DNS의 위치로 추정합니다. 로컬 DNS가 **EDNS Client Subnet**을 지원하면 사용자 IP의 앞부분을 함께 보내 주어 더 정확해집니다.[^r53edns]

### 둘의 차이

| | Anycast | GeoDNS |
|---|---|---|
| 사용자가 받는 IP | 어디서나 같다 | 위치마다 다르다 |
| 고르는 쪽 | 인터넷 라우터 (BGP) | DNS 서버 |
| 한 곳이 죽으면 | 그곳이 경로 광고를 멈추면 다른 곳으로 간다 | DNS 답을 바꾸고, 캐시가 만료되길 기다린다 |
| 예 | Cloudflare, AWS Global Accelerator[^ga] | Route 53 지리적 라우팅 |

> ➕ **보충**: CDN마다 방식이 다릅니다. CloudFront는 기본적으로 **DNS**가 지연이 가장 낮은 엣지로 안내합니다.[^cfhow] Global Accelerator는 Anycast IP로 요청을 받아 AWS 망으로 전달하는 서비스이며, CDN과 역할이 다릅니다.

## 3단계. GSLB로 살아 있는 지역 서버 고르기

**문제**: API 요청은 지역 데이터센터로 가야 합니다. 그런데 단순한 DNS는 등록된 IP를 알려 줄 뿐, **그 서버가 죽었는지 모릅니다.**
**해결**: GSLB는 서버 상태, 부하, 사용자 위치를 보고 **알맞은 데이터센터의 IP를 답합니다.** 여기서 다루는 것은 DNS 방식이며, 강의는 F5, Citrix, AWS Route 53을 예로 듭니다.

![로컬 DNS가 GSLB에게 물어 IP를 받아 오는 여섯 단계](images/11/05-gslb-flow.png)

- **3번이 핵심입니다.** 원래 DNS가 "이 이름은 GSLB가 담당한다"고 넘깁니다. 이를 **권한 위임**이라고 합니다.
- GSLB는 **IP만 알려 줍니다.** 이후의 API 요청은 GSLB를 거치지 않고 데이터센터로 바로 갑니다.

### 데이터센터가 죽으면

![DC 1이 죽어 GSLB가 DC 2의 IP를 답하는 구조](images/11/06-failover.png)

**새 고민: 바로 바뀌지는 않습니다.** 로컬 DNS가 이전 IP를 **TTL**(답을 기억해도 되는 시간) 동안 기억하기 때문입니다. 걸리는 시간은 대략 이렇습니다.

```
전환 시간 ≈ 장애로 판단하는 시간 + DNS TTL
예) 30초마다 확인, 3번 연속 실패 → 약 90초
    + TTL 60초 = 길면 약 150초        (설명용 계산)
```

TTL을 줄이면 전환은 빨라지지만 DNS 조회가 늘어납니다. Route 53 문서는 장애 전환용 레코드에 60초나 120초를 흔히 쓴다고 안내합니다.[^r53ttl]

> ➕ **보충**: 위 계산은 보장된 값이 아니며 더 길어질 수 있습니다. 브라우저나 운영체제가 IP를 더 오래 기억하거나, 이미 맺은 연결을 계속 쓸 수 있습니다. 그래서 앱에도 타임아웃과 재시도가 필요합니다.

### 어떤 규칙으로 고를까

| 규칙 | 고르는 기준 | 강의 예시 |
|---|---|---|
| 지리 (Geolocation) | 사용자의 위치 | 미국, 캐나다면 `us-west` |
| 상태 확인 (Health check) | 살아 있는가 | `UP`일 때만 보낸다 |
| 부하 (Load) | 서버 부하 | 80% 미만일 때 보낸다 |
| 대역폭 (Bandwidth) | 회선 사용률 | 70% 미만일 때 보낸다 |
| 지연 (Latency) | 응답이 빠른 곳 | 더 빠른 쪽으로 보낸다 |
| 라운드 로빈 | 순서대로 | 세 지역을 번갈아 |
| 재해 복구 (DR) | 주 지역의 장애 | `us-west`가 죽으면 `eu-central` |
| 사용자 유형 (Profile) | VIP 여부 | VIP 전용 서버 |

- 실제로는 **섞어 씁니다.** 예를 들어 "정상인 곳 중에서 지연이 가장 낮은 곳"입니다.
- **지리와 지연은 다릅니다.** 가까운 나라라도 회선이 돌아가면 느릴 수 있습니다. 데이터를 특정 지역에 두어야 하면 지리, 속도가 목적이면 지연이 어울립니다.
- 조건에 맞는 곳이 하나도 없을 때 어디로 보낼지도 정해 둡니다.

> **강의와 다르게 쓴 부분**: **사용자 유형 라우팅은 DNS 방식 GSLB만으로는 어렵습니다.** DNS 질문에는 로그인 정보가 없어 VIP인지 알 수 없습니다. 로그인 후 VIP용 도메인을 알려 주거나, HTTP 요청을 볼 수 있는 로드 밸런서나 API 게이트웨이에서 나누어야 합니다.

### GSLB 안쪽은 어떻게 생겼나

![관리자 규칙, 점검 에이전트, 통계, DNS 갱신으로 이어지는 GSLB 내부](images/11/07-gslb-inside.png)

| 부품 | 하는 일 |
|---|---|
| 규칙 서버 | 관리자가 정한 규칙을 배포할 수 있는 형태로 만든다 |
| HTTP 에이전트 | `curl http://paystub.com/healthcheck`처럼 웹 응답을 확인한다 |
| DNS 에이전트 | `dig`로 DNS 응답을 확인한다 |
| 통계 수집기, 시계열 DB | 점검 결과를 시간 순서로 쌓는다 |
| DNS 서버 | 규칙과 점검 결과에 따라 알려 줄 IP를 바꾼다 |

에이전트를 **여러 지역에 두는 이유**가 있습니다. 한 곳에서만 확인하면 그곳의 회선 문제를 서버 장애로 착각할 수 있습니다. Route 53도 여러 지역의 확인 결과를 모아 판단합니다.[^r53hc]

> 강의는 바뀐 DNS 정보를 외부 DNS 서버로 "전파한다"고 합니다. 실제로 밀어 넣는 것은 아닙니다. 다른 DNS가 TTL이 끝난 뒤 **다시 물어볼 때** 새 값을 받아 갑니다.

## 4단계. 인터넷이 끊겨도 일하기

**문제**: CDN과 GSLB는 모두 **인터넷이 연결되어 있을 때만** 도움이 됩니다. 현장의 회선이 끊기면 가장 가까운 데이터센터에도 갈 수 없습니다.
**해결**: 요구사항대로 현장 안에 **로컬 서버**를 둡니다. 강의의 마지막 그림에는 이 서버가 보이지 않지만, "끊겨도 동작"을 만족하려면 꼭 필요합니다.

![끊긴 동안 로컬 서버에 저장하고 복구되면 전송하는 순서](images/11/08-local-server.png)

어디가 끊겼는지에 따라 살아남는 범위가 다릅니다.

| 끊긴 곳 | 계속 쓸 수 있는 것 |
|---|---|
| 본사만 | 지역 데이터센터의 API와 DB |
| 데이터센터 한 곳 | GSLB가 안내하는 다른 데이터센터 |
| 현장의 인터넷 전체 | 현장 로컬 서버에 있는 화면과 데이터 |

> ➕ **보충**: 실제로 만들 때 챙길 것
> - **중복 방지**: 서버는 저장했는데 "받았음" 응답만 유실되면 같은 기록을 다시 보냅니다. 기록마다 고유 ID를 붙이고, 이미 받은 ID는 건너뜁니다. ID를 만드는 방법은 [9. 고유 ID 생성기](9_Unique_ID_generator_in_distributed_system.md)에서 다룹니다.
> - **함께 저장**: 업무 데이터와 "보낼 목록"은 한 트랜잭션으로 저장합니다. 따로 저장하면 하나만 남을 수 있습니다. 이 방식을 **transactional outbox**라고 합니다.[^outbox]
> - **같은 도메인**: 끊긴 동안에도 `constsite.com`이 열리려면 현장 내부 DNS가 이 이름을 로컬 서버로 안내해야 합니다. 로컬 서버에는 HTTPS 인증서도 필요합니다.

## 5단계. 나뉜 DB 동기화하기

**문제**: 지역마다 DB가 따로 있지만, 공통 코드는 모두 같아야 하고 통계는 본사에 모여야 합니다.
**해결**: 전부 복제하지 않고 **데이터 종류마다 방향을 정합니다.**

![기준 데이터는 본사에서 내려가고 통계는 본사로 올라가는 구조](images/11/09-db-sync.png)

| 종류 | 뜻과 예 | 방향 |
|---|---|---|
| Reference (참조) | 분류 코드, 국가, 측정 단위 | 본사 → 지역 |
| Metadata (메타데이터) | 자원, 공정을 설명하는 정보 | 본사 → 지역 (아래 참고) |
| Master (마스터) | 고객, 제품 | 강의 그림에 동기화 선이 없다 |
| Event (이벤트) | 사용자 행동, 작업 기록 | 강의에 방향이 없다. 이 문서는 지역에 둔다고 가정 |
| Stats (통계) | 프로젝트 진행률 | 지역 → 본사 |

> **강의 안에서 서로 다른 부분**: 설명 글은 메타데이터를 본사와 지역이 **양방향**으로 맞춘다고 하지만, 두 그림의 화살표는 모두 **본사 → 지역**입니다. 이 문서는 그림대로 한 방향을 기본으로 삼았습니다. 고치는 곳이 한 곳이면 충돌이 생기지 않기 때문입니다.

지역에서도 고쳐야 한다면 양방향이 필요합니다. 그때는 두 가지를 풀어야 합니다.[^ogg]

- **충돌**: 양쪽이 같은 행을 동시에 고치면 어느 값을 남길지 규칙이 있어야 한다.
- **무한 반복**: 본사에서 온 변경을 지역이 다시 본사로 보내지 않게 막아야 한다.

충돌을 다루는 방법은 [8. 키-값 저장소](8_Design_key_value_store.md)에서 더 볼 수 있습니다.

### 도구

| 방법 | 특징 |
|---|---|
| 직접 만든 스크립트 | 원하는 대로 만들 수 있지만 재시도와 중복 처리도 직접 해야 한다 |
| DB 자체 복제 | MySQL은 원본의 바이너리 로그에 적힌 변경을 복제본이 받아 실행한다.[^mysqlbin] PostgreSQL, MongoDB에도 복제 기능이 있다 |
| 동기화 전용 도구 | Oracle GoldenGate. 양방향과 충돌 처리를 지원한다[^ogg] |

> ➕ **보충: 오래 끊기면 복제도 깨질 수 있습니다.** MySQL 복제본은 항상 연결되어 있지 않아도 되지만,[^mysqlrep] 원본의 바이너리 로그는 기본 30일이 지나면 만료됩니다.[^mysqlexp] 필요한 로그가 지워지면 처음부터 다시 맞춰야 합니다. PostgreSQL의 복제 슬롯은 반대로 받아 가지 않은 로그를 **지우지 않고 계속 쌓아** 디스크를 채울 수 있습니다.[^pgslot] 그래서 동기화가 얼마나 밀렸는지 감시해야 합니다.

## 6단계. 큰 파일 동기화하기

**문제**: 도면 같은 큰 파일을 보내면 느린 회선을 다 차지하고, 중간에 끊기면 처음부터 다시 보내야 합니다.
**해결**: 중앙 서버를 기준으로 삼고, **나눠서, 압축해서, 속도를 제한해** 보냅니다. 강의의 예시는 이렇습니다.

```bash
rsync -avz --bwlimit=100 part_* user@remote:/destination/path
```

| 부분 | 뜻 |
|---|---|
| `-a` | 폴더 구조, 권한, 수정 시각 등을 유지한다 |
| `-v` | 진행 내용을 자세히 보여 준다 |
| `-z` | 압축해서 보낸다 |
| `--bwlimit=100` | **초당 100KiB**로 제한한다. 100Mbps가 아니다[^rsync] |
| `part_*` | 미리 나눠 둔 조각 파일들 |

> ➕ **보충**
> - rsync는 기본적으로 전송이 끊기면 받던 파일을 지웁니다. `--partial`을 붙이면 받은 부분을 남겨 다음 전송이 빨라집니다.[^rsync]
> - 이미 있는 파일은 달라진 부분만 보낼 수 있습니다. JPEG나 ZIP처럼 이미 압축된 파일은 `-z`의 효과가 작습니다.
> - 강의가 함께 든 **FTP는 비밀번호와 내용을 암호화하지 않습니다.**[^ftp] 급여 정보에는 SFTP나 SSH를 쓰는 rsync가 낫습니다.

## 7단계. 느린 회선에서 덜 답답하게

**문제**: 지연이 2초면 요청을 다섯 번 차례로 주고받는 화면은 10초가 걸립니다.
**해결**: **적게, 모아서, 기다리지 않게** 보냅니다.

| 전략 | 클라이언트와 서버가 할 일 |
|---|---|
| 필요한 것만 | 화면에 쓰는 필드만, 바뀐 것만 보낸다 |
| 압축 | 응답을 압축한다 |
| 묶기 (batching) | 작은 요청 여러 개를 하나로 합쳐 왕복 횟수를 줄인다 |
| 비동기 | 오래 걸리는 일은 뒤에서 하고 화면을 막지 않는다 |
| 캐시 | 정적 파일과 자주 쓰는 값을 기기에 저장한다 |
| 네트워크 경로 | CDN, Anycast DNS, BGP 경로를 활용한다 |
| 감시 | 동기화가 밀리거나 끊긴 현장을 찾는다 |

### 앱의 형태

| | 설치 | 오프라인 |
|---|---|---|
| 일반 웹 앱 | 필요 없다. CDN으로 배포한다 | 기본적으로 어렵다 |
| PWA (앱처럼 쓰는 웹) | 브라우저에서 추가할 수 있다 | **서비스 워커**로 가능하다[^pwa] |
| 네이티브 앱 (Swift, Android, Flutter) | 필요하다 | 가능하다 |

> ➕ **보충**
> - **프로토콜**: 강의는 HTTP와 gRPC를 듭니다. HTTP/2는 TCP를 쓰기 때문에 패킷 하나가 유실되면 뒤의 데이터가 함께 기다립니다.[^h2] HTTP/3의 바탕인 QUIC은 유실된 패킷에 담긴 스트림만 기다립니다.[^quic] 손실이 많은 회선이라면 검토할 만합니다.
> - **브라우저 저장소**: `localStorage`는 약 5MiB까지만 저장하고,[^quota] `sessionStorage`는 탭을 닫으면 지워집니다. OWASP는 민감한 정보를 `localStorage`에 두지 말라고 권합니다.[^owasp] **급여명세서 내용을 여기에 저장하면 안 됩니다.**

---

## 헷갈리기 쉬운 것

| | 로드 밸런서 | GSLB (DNS 방식) | CDN |
|---|---|---|---|
| 고르는 대상 | 한 지역 안의 **서버** | 여러 지역의 **데이터센터** | 파일을 줄 **엣지** |
| 실제 데이터가 지나가나 | 대체로 지나간다 | **지나가지 않는다** (IP만 답한다) | 지나간다 |
| 저장하나 | 보통 아니다 | 아니다 | 파일을 저장한다 |

셋은 경쟁 관계가 아닙니다. GSLB가 데이터센터를 고르면, 그 안에서는 [1장의 로드 밸런서](1_Scale_from_zero_to_millions_of_users.md)가 서버를 고릅니다. CDN도 엣지를 고를 때 GSLB와 같은 기술을 씁니다.

### 도메인은 하나일까 둘일까

요구사항은 "모든 현장이 `constsite.com`"인데, 강의의 마지막 그림은 API에 `api.constsite.com`을 씁니다. 현장마다 주소가 다르지 않다는 점에서는 요구사항과 맞지만, 정적 파일과 API의 도메인은 둘로 나뉩니다.

| | 도메인을 나눈다 (강의) | 하나만 쓴다 |
|---|---|---|
| 방법 | `constsite.com`은 CDN, `api.constsite.com`은 GSLB | CDN이 모두 받고 `/api/*`만 API 서버로 넘긴다 |
| 장점 | 역할이 분명하다 | 브라우저에게는 같은 출처라 CORS 설정이 필요 없다 |
| 챙길 것 | ➕ 출처가 달라 **CORS** 설정이 필요하다[^cors] | ➕ API 응답이 캐시되지 않게 하고, CDN이 지역 서버를 고르는 방법을 정해야 한다 |

CloudFront는 경로별로 다른 원본과 캐시 규칙을 정할 수 있습니다.[^cfbeh]

## 완성된 그림

![CDN, GSLB, 지역 데이터센터, 현장 로컬 서버를 합친 전체 구조](images/11/10-overview.png)

실선은 데이터, 점선은 주소 질문과 상태 확인입니다. 강의의 마지막 그림에 요구사항의 로컬 서버를 더했습니다. 로컬 DNS는 그림을 단순하게 하려고 뺐습니다.

## 복습 질문

먼저 답해 보고 펼쳐 보세요.

<details>
<summary>1. <code>ui.js</code>와 <code>/api/query?id=user1</code>을 왜 다른 방법으로 처리할까?</summary>

`ui.js`는 누구에게나 같으므로 CDN에 복사해 두면 됩니다. API 결과는 사람마다 다르고 지역 DB를 읽어야 하므로, GSLB로 알맞은 지역의 서버에 연결합니다.
</details>

<details>
<summary>2. Anycast와 GeoDNS는 무엇이 다를까?</summary>

Anycast는 모두에게 같은 IP를 주고 인터넷 라우터가 길을 고릅니다. GeoDNS는 위치에 따라 다른 IP를 알려 줍니다. 둘 다 지리적으로 가장 가까운 서버를 보장하지는 않습니다.
</details>

<details>
<summary>3. DC 1이 죽어 GSLB가 답을 DC 2로 바꿨다. 그런데도 일부 사용자가 계속 실패하는 이유는?</summary>

로컬 DNS나 브라우저가 DC 1의 IP를 아직 기억하고 있기 때문입니다. TTL이 지나야 다시 물어봅니다. TTL을 짧게 잡고, 앱에도 타임아웃과 재시도를 둡니다.
</details>

<details>
<summary>4. CDN과 GSLB가 모두 있다. 현장의 인터넷이 끊기면 어떻게 될까?</summary>

둘 다 인터넷이 있어야 하므로 도움이 되지 않습니다. 현장 로컬 서버가 요청을 받아 저장하고, 복구된 뒤 밀린 기록을 보내야 합니다. 이때 고유 ID로 중복 저장을 막습니다.
</details>

<details>
<summary>5. 메타데이터를 양방향으로 동기화하면 무엇을 더 풀어야 할까?</summary>

같은 행을 양쪽에서 고쳤을 때의 충돌 규칙과, 받은 변경을 되돌려 보내는 무한 반복을 막는 장치가 필요합니다. 고치는 곳을 본사 한 곳으로 정하면 둘 다 피할 수 있습니다.
</details>

## 참고 자료

강의 자료 「CDN & GSLB」를 바탕으로 했고, 아래 문서로 내용을 확인했습니다. 그림의 IP는 문서 예시용 주소입니다(RFC 5737). (확인일: 2026-12-28)

[^az]: [Amazon EC2 – Regions and Zones](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/using-regions-availability-zones.html)
[^cfhow]: [Amazon CloudFront – How CloudFront delivers content](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/HowCloudFrontWorks.html)
[^mdncache]: [MDN – HTTP caching](https://developer.mozilla.org/en-US/docs/Web/HTTP/Guides/Caching)
[^cfgeo]: [Cloudflare – Traffic not being sent to the geographically closest data center](https://developers.cloudflare.com/support/troubleshooting/general-troubleshooting/geographic-traffic-routing/)
[^rfc4786]: [RFC 4786 – Operation of Anycast Services](https://www.rfc-editor.org/rfc/rfc4786.txt)
[^r53edns]: [Amazon Route 53 – How Route 53 uses EDNS0 to estimate the location of a user](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/routing-policy-edns0.html)
[^ga]: [AWS – What is AWS Global Accelerator?](https://docs.aws.amazon.com/global-accelerator/latest/dg/what-is-global-accelerator.html)
[^r53ttl]: [Amazon Route 53 – Best practices for DNS](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/best-practices-dns.html)
[^r53hc]: [Amazon Route 53 – How Route 53 determines whether a health check is healthy](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/dns-failover-determining-health-of-endpoints.html)
[^outbox]: [AWS Prescriptive Guidance – Transactional outbox pattern](https://docs.aws.amazon.com/prescriptive-guidance/latest/cloud-design-patterns/transactional-outbox.html)
[^ogg]: [Oracle GoldenGate – Bi-Directional Replication](https://docs.oracle.com/en/database/goldengate/core/26/ggsol/administer-configuring-bi-directional-replication.html)
[^mysqlbin]: [MySQL 8.4 – Binary Log File Position Based Replication](https://dev.mysql.com/doc/refman/8.4/en/binlog-replication-configuration-overview.html)
[^mysqlrep]: [MySQL 8.4 – Replication](https://dev.mysql.com/doc/refman/8.4/en/replication.html)
[^mysqlexp]: [MySQL 8.4 – Binary Logging Options and Variables](https://dev.mysql.com/doc/refman/8.4/en/replication-options-binary-log.html)
[^pgslot]: [PostgreSQL – Logical Decoding Concepts](https://www.postgresql.org/docs/current/logicaldecoding-explanation.html)
[^rsync]: [rsync – man page](https://download.samba.org/pub/rsync/rsync.1)
[^ftp]: [RFC 2577 – FTP Security Considerations](https://www.rfc-editor.org/rfc/rfc2577.txt)
[^pwa]: [MDN – Offline and background operation](https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Guides/Offline_and_background_operation)
[^h2]: [RFC 9113 – HTTP/2](https://www.rfc-editor.org/rfc/rfc9113.txt)
[^quic]: [RFC 9000 – QUIC](https://www.rfc-editor.org/rfc/rfc9000.txt)
[^quota]: [MDN – Storage quotas and eviction criteria](https://developer.mozilla.org/en-US/docs/Web/API/Storage_API/Storage_quotas_and_eviction_criteria)
[^owasp]: [OWASP – HTML5 Security Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/HTML5_Security_Cheat_Sheet.html)
[^cors]: [MDN – Cross-Origin Resource Sharing (CORS)](https://developer.mozilla.org/en-US/docs/Web/HTTP/Guides/CORS)
[^cfbeh]: [Amazon CloudFront – Cache behavior settings](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/DownloadDistValuesCacheBehavior.html)
