# 1. 사용자 수에 따른 시스템 확장 (Scale From Zero To Millions Of Users)

> **한 줄 요약**: 서버 한 대로 시작해서, **막히는 곳이 생길 때마다 그 문제를 푸는 부품을 하나씩 붙여** 나간다.

부품 이름을 외우기보다 **"무엇이 막혀서 이걸 붙였나"** 를 따라가면 됩니다. `➕ 보충` 표시는 강의 자료에 없어 공식 문서 등으로 덧붙인 내용입니다.

## 한눈에 보기

| 단계 | 막힌 문제 | 붙이는 것 | 새로 생기는 고민 |
|:---:|---|---|---|
| 1 | 서비스를 시작해야 한다 | 서버 한 대 | 웹과 DB가 자원을 나눠 쓴다 |
| 2 | 웹과 DB를 따로 키울 수 없다 | DB 분리 | 어떤 DB를 쓸까 |
| 3 | 웹 서버 한 대로는 부족하고, 죽으면 끝이다 | 로드 밸런서 + 서버 여러 대 | 로그인 정보는 어느 서버에? |
| 4 | 서버마다 가진 정보가 다르다 | 무상태(stateless) 웹 서버 | 상태를 둘 공유 저장소가 필요하다 |
| 5 | DB에 읽기가 몰린다 | DB 복제 | 복제 지연 |
| 6 | 같은 데이터를 계속 조회한다 | 캐시 | 원본과 값이 달라질 수 있다 |
| 7 | 먼 곳의 사용자는 느리다 | CDN | 비용, 오래된 파일 |
| 8 | 오래 걸리는 작업이 응답을 막는다 | 메시지 큐 | 중복 처리 |
| 9 | 쓰기와 데이터 양이 DB 한 대를 넘는다 | 샤딩 | 조인, 재분배, 핫스팟 |
| 10 | 서버가 많아 손으로 관리할 수 없다 | 로그·지표·자동화 | – |

이 순서는 이해를 돕기 위한 것입니다. 실제로는 **지금 병목인 곳부터** 손봅니다.

---

## 1단계. 서버 한 대로 시작

웹 애플리케이션과 DB가 모두 한 서버에 있습니다. 사용자는 먼저 DNS에 주소를 묻고, 받은 IP로 접속합니다.

```mermaid
sequenceDiagram
    participant U as 사용자
    participant D as DNS
    participant W as 웹 서버
    U->>D: api.example.com 의 IP는?
    D-->>U: IP 주소
    U->>W: 그 IP로 HTTP 요청
    W-->>U: HTML 또는 JSON
```

DNS는 **주소만 알려 줍니다.** 실제 요청은 DNS를 거치지 않고 웹 서버로 바로 갑니다.

## 2단계. DB를 따로 떼어 내기

**문제**: 웹과 DB가 같은 CPU와 메모리를 두고 경쟁합니다.
**해결**: 서버를 나누면 각자 필요한 만큼 따로 키울 수 있습니다.

```mermaid
flowchart LR
    U[사용자] <-->|요청 / 응답| W[웹 서버]
    W <-->|CRUD / 데이터| DB[(DB)]
```

### 어떤 DB를 고를까

| | 관계형 (RDBMS) | 비관계형 (NoSQL) |
|---|---|---|
| 예 | MySQL, Oracle, PostgreSQL | Cassandra, HBase, DynamoDB, CouchDB, Neo4j |
| 데이터 모양 | 정해진 표와 관계 | 문서, 키-값, 그래프 등 다양 |
| 먼저 떠올릴 때 | 조인과 트랜잭션이 중요할 때 | 아주 낮은 지연, 비정형 데이터, 방대한 양이 필요할 때 |

- NoSQL이 빠를 수 있는 이유는 조회할 모양 그대로 미리 저장하고(비정규화), 여러 서버가 나눠 처리하기 때문입니다. **NoSQL이라서 무조건 빠른 것은 아닙니다.**
- JSON을 저장한다고 꼭 NoSQL이 필요한 것도 아닙니다. PostgreSQL도 `json`, `jsonb` 타입을 지원합니다.[^pgjson]

## 3단계. 웹 서버를 여러 대로 늘리기

서버가 버거울 때 방법은 두 가지입니다.

| | 수직 확장 (Scale up) | 수평 확장 (Scale out) |
|---|---|---|
| 방법 | 더 좋은 서버로 바꾼다 | 서버 수를 늘린다 |
| 비유 | 더 힘센 직원 한 명 | 직원 여러 명 |
| 장점 | 단순하다. 트래픽이 적을 때 좋다 | 한 대가 죽어도 나머지가 받는다 |
| 한계 | 사양에 끝이 있고, 그 한 대가 죽으면 멈춘다 | 요청을 나누고 상태를 관리해야 한다 |

여러 대로 늘리면 사용자가 **어느 서버로 갈지** 정해 줄 것이 필요합니다. 그것이 로드 밸런서입니다.

```mermaid
flowchart LR
    U[사용자] -->|공인 IP| LB{{로드 밸런서}}
    subgraph ASG[오토 스케일링 그룹]
        W1[웹 서버 1]
        W2[웹 서버 2]
    end
    LB -->|사설 IP| W1
    LB -->|사설 IP| W2
```

- **로드 밸런서**: 요청을 나눠 주고, 서버 상태를 확인해 정상인 서버에만 보냅니다.[^alb] 웹 서버는 사설 IP만 가져도 되므로 인터넷에 직접 드러내지 않을 수 있습니다.[^elb]
- **오토 스케일링 그룹**: 부하에 따라 서버 수를 자동으로 늘리고 줄입니다. 예를 들어 "평균 CPU 50% 유지"처럼 목표를 정합니다.[^asg]

> ➕ **보충**: 최소·최대 대수도 함께 정합니다. 자동 조정은 그 범위 안에서 움직입니다.[^asglimit] 새 서버가 뜨는 데 시간이 걸리므로 목표를 90%처럼 높게 잡으면 늘어나기 전에 과부하가 올 수 있습니다.

## 4단계. 웹 서버에서 상태 빼기 (Stateless)

**문제**: 서버 1에 로그인했는데 다음 요청이 서버 2로 가면, 서버 2에는 세션이 없어 로그인이 풀립니다.

```mermaid
flowchart LR
    U[사용자] -->|"① 로그인"| A["서버 1<br/>세션 있음"]
    U -->|"② 다음 요청"| B["서버 2<br/>세션 없음 ❌"]
```

**해결**: 세션과 프로필 이미지를 서버 밖 공유 저장소에 둡니다.

```mermaid
flowchart LR
    U[사용자] --> LB{{로드 밸런서}}
    LB --> A[서버 1]
    LB --> B[서버 2]
    A --> S[("공유 저장소<br/>세션, 이미지")]
    B --> S
```

이제 어느 서버로 가도 결과가 같습니다. 서버를 마음대로 늘리고 줄일 수 있으므로 **오토 스케일링이 제대로 동작하기 위한 조건**입니다.

> ➕ **보충**
> - 실무에서는 보통 세션은 Redis나 DB에, 이미지는 S3 같은 오브젝트 스토리지에 나눠 둡니다.
> - 한 사용자를 같은 서버로만 보내는 **스티키 세션**도 있지만, 그 서버가 사라지면 세션도 잃습니다. Twelve-Factor App은 여기에 의존하지 말라고 합니다.[^12f]

## 5단계. DB 복제로 읽기 나누기

**문제**: 웹 서버는 늘었는데 DB는 한 대입니다. 많은 서비스는 쓰기보다 읽기가 훨씬 많습니다.
**해결**: 쓰기는 원본(Primary)이 받고, 읽기는 복제본(Replica)이 나눠 받습니다.

```mermaid
flowchart LR
    W[웹 서버들] -->|쓰기| P[("원본")]
    P -.->|복제| R1[("복제본 1")]
    P -.->|복제| R2[("복제본 2")]
    W -->|읽기| R1
    W -->|읽기| R2
```

| 상황 | 대응 |
|---|---|
| 복제본 장애 | 다른 복제본이나 원본이 읽기를 대신 받는다 |
| 원본 장애 | 복제본 하나를 새 원본으로 승격한다 (failover) |

**새 고민: 복제 지연.** MySQL 복제는 기본이 비동기라서[^mysql] 방금 쓴 글이 복제본에는 아직 없을 수 있습니다. 글 저장 직후의 화면처럼 최신 값이 꼭 필요한 읽기는 원본에서 읽는 방법이 있습니다. 또 아직 복제되지 않은 쓰기는 원본이 죽으면 잃을 수 있습니다.

> 강의의 Master/Slave는 원본/복제본과 같은 뜻입니다. MySQL 공식 문서는 지금 source/replica라고 부릅니다.

## 6단계. 캐시로 DB 조회 줄이기

**문제**: 인기 상품처럼 같은 데이터를 수천 번 조회합니다.
**해결**: 한 번 읽은 결과를 빠른 메모리 저장소(Redis 등)에 잠시 보관합니다.

```mermaid
sequenceDiagram
    participant W as 웹 서버
    participant C as 캐시
    participant D as DB
    W->>C: 상품 42 있어?
    alt 있다 (cache hit)
        C-->>W: 상품 42
    else 없다 (cache miss)
        C-->>W: 없음
        W->>D: 상품 42 조회
        D-->>W: 상품 42
        W->>C: 저장 (만료 시간 포함)
    end
```

이 방식을 **cache-aside**라고 합니다. 강의 그림은 화살표가 DB에서 캐시로 바로 가지만, cache-aside에서 캐시에 저장하는 쪽은 **웹 서버(애플리케이션)** 입니다.[^cacheaside]

### 캐시를 쓸 때 확인할 것

| 확인할 것 | 이유와 방법 |
|---|---|
| 자주 읽고 드물게 바뀌는가 | 자주 바뀌면 캐시가 금방 틀린 값이 된다 |
| 만료 시간(TTL)은 | 너무 짧으면 DB로 몰리고, 너무 길면 옛날 값이 남는다 |
| 원본과 값이 다르면 | cache-aside에서는 **DB를 먼저 수정하고 캐시를 지운다.** 그래도 잠깐 옛 값이 보일 수 있다[^cacheaside] |
| 메모리가 차면 | 정해 둔 정책에 따라 키를 내보낸다. 만료(TTL)와는 다른 장치다[^redis] |
| 캐시 서버가 죽으면 | 요청이 DB로 한꺼번에 몰린다. 캐시도 여러 대로 둔다 |

마지막 항목처럼 **하나가 죽으면 전체가 멈추는 지점**을 SPOF(Single Point of Failure, 단일 장애점)라고 합니다. 캐시뿐 아니라 로드 밸런서와 DB에도 같은 질문을 던져야 합니다.

## 7단계. CDN으로 가까운 곳에서 보내기

**문제**: 서버가 미국 서부에 있으면 아시아 사용자는 거리 때문에 느립니다.
**해결**: 이미지, 동영상, CSS, JavaScript 같은 정적 파일을 사용자와 가까운 서버에 복사해 둡니다. 강의 예시로는 600ms 걸리던 것이 20ms로 줄어듭니다(설명용 숫자).

```mermaid
sequenceDiagram
    participant A as 사용자 A
    participant B as 사용자 B
    participant C as CDN (한국)
    participant O as 원본 서버 (미국)
    A->>C: logo.png
    C->>O: 없으니 가져오기
    O-->>C: logo.png
    C-->>A: logo.png (CDN에도 저장)
    B->>C: logo.png
    C-->>B: 저장해 둔 파일로 바로 응답
```

첫 요청은 원본까지 다녀오고, 다음 사용자부터 빨라집니다.

| 고민 | 대응 |
|---|---|
| 전송 비용 | 자주 쓰이지 않는 파일까지 올릴 필요는 없다 |
| 만료 시간 | 너무 길면 옛 파일이 남고, 너무 짧으면 원본 요청이 늘어난다 |
| 파일이 바뀌었을 때 | 무효화(invalidation)하거나 `logo.v2.png`처럼 이름을 바꾼다. CloudFront는 자주 바뀌는 파일에 버전 이름을 권한다[^cfinv] |
| CDN 장애 | 장애를 감지하고 원본에서 받을 수 있게 준비한다 |

자세한 내용은 [11. CDN과 GSLB](11_CDN_GSLB.md)에서 다룹니다.

## 8단계. 메시지 큐로 오래 걸리는 일 미루기

**문제**: 사진을 올릴 때마다 변환이 끝나기를 기다리면 응답이 느립니다.
**해결**: "이 사진을 변환해 줘"라는 메시지만 남기고 바로 응답합니다. 실제 작업은 워커가 나중에 합니다. 식당에서 주문서를 걸어 두면 주방이 순서대로 가져가는 것과 비슷합니다.

```mermaid
flowchart LR
    U[사용자] <-->|"업로드 / 바로 응답"| P["웹 서버<br/>(Producer)"]
    P -->|publish| Q[["브로커 / 큐"]]
    Q -->|consume| C1["워커 1<br/>(Consumer)"]
    Q -->|consume| C2["워커 2<br/>(Consumer)"]
```

- 웹 서버와 워커를 **따로 늘릴 수 있습니다.** 큐가 쌓이면 워커만 늘립니다.
- 워커가 잠깐 죽어도 메시지는 큐에 남아, 살아난 뒤 이어서 처리할 수 있습니다.

> ➕ **보충**: 같은 메시지가 두 번 올 수 있습니다. Amazon SQS 문서도 여러 번 처리해도 문제가 없도록 **멱등(idempotent)** 하게 만들라고 안내합니다.[^sqs] 결제라면 주문번호로 이미 처리했는지 확인하는 식입니다.

## 9단계. 샤딩으로 DB 나누기

**문제**: 복제는 읽기만 나눕니다. 모든 쓰기는 여전히 원본 한 대로 가고, 복제본마다 전체 데이터를 가집니다.
**해결**: 데이터를 여러 DB에 **나눠** 저장합니다. 나누는 기준이 되는 값을 샤드 키라고 합니다.

```mermaid
flowchart LR
    W[웹 서버] --> R{"user_id % 3"}
    R -->|0| S0[("샤드 0<br/>사용자 3, 6, 9")]
    R -->|1| S1[("샤드 1<br/>사용자 1, 4, 7")]
    R -->|2| S2[("샤드 2<br/>사용자 2, 5, 8")]
```

| 새 고민 | 무슨 일인가 | 대응 |
|---|---|---|
| 샤드 키 선택 | 한번 정하면 바꾸기 어렵다 | 자주 하는 조회가 한 샤드에서 끝나고, 부하가 고르게 퍼지는 키를 고른다 |
| 재분배 (resharding) | `% 3`을 `% 4`로 바꾸면 대부분의 데이터가 이동한다 | [7. 안정 해시](7_Design_consistent_hashing.md)로 이동량을 줄인다 |
| 핫스팟 (celebrity problem) | 유명인 한 명 때문에 한 샤드만 바쁘다 | 그 키를 더 잘게 나누거나 캐시를 둔다 |
| 샤드 간 조인 | 필요한 데이터가 서로 다른 DB에 있다 | 비정규화로 함께 읽는 데이터를 한 샤드에 모은다[^shard] |

샤딩은 얻는 만큼 복잡해집니다. 보통 수직 확장, 복제, 캐시를 먼저 검토하고 그래도 부족할 때 씁니다.

### 복제와 샤딩, 헷갈리지 않기

| | 복제 (Replication) | 샤딩 (Sharding) |
|---|---|---|
| 각 DB가 가진 것 | **똑같은** 데이터 | **서로 다른** 데이터 |
| 늘어나는 것 | 읽기 처리량, 가용성 | 쓰기 처리량, 저장 용량 |
| 비유 | 같은 책을 여러 권 복사 | 백과사전을 권별로 나눠 보관 |

둘은 함께 쓸 수 있습니다. 샤드마다 복제본을 두면 됩니다.

## 10단계. 로그, 지표, 자동화

서버가 수십 대면 하나씩 접속해 확인할 수 없습니다.

```mermaid
flowchart LR
    S[서버들] -->|"로그 전송"| T[("중앙 저장소")]
    T --> P["후속 파이프라인<br/>검색, 분석, 알림"]
```

- **로그**: 무슨 일이 있었는지 남긴 기록. 예) `주문 42 결제 실패`
- **지표(metric)**: 시간에 따른 숫자. 예) CPU 사용률, 초당 요청 수, 오류율

| 도구 | 주로 맡는 일 |
|---|---|
| Jenkins | 빌드, 테스트, 배포 같은 작업 자동 실행 |
| Terraform | 서버, 네트워크 등 인프라를 코드로 만들고 변경 |
| Ansible | 서버 설정과 프로그램 설치 자동화 |

---

## 완성된 그림

위에서 붙인 부품을 모두 모으면 이렇게 됩니다.

```mermaid
flowchart TD
    U[사용자] -->|정적 파일| CDN[CDN]
    U -->|API 요청| LB{{로드 밸런서}}
    LB --> W["웹 서버들<br/>무상태, 오토 스케일링"]
    W --> C[("Redis 등<br/>캐시, 세션")]
    W --> DB[("DB<br/>복제 + 샤딩")]
    W --> S[("오브젝트 스토리지<br/>이미지, 정적 파일")]
    W --> Q[[메시지 큐]]
    Q --> K[워커들]
    K --> S
    CDN -->|없을 때만| S
```

DNS, 로그, 지표는 그림을 단순하게 하려고 뺐습니다.

## 복습 질문

먼저 답해 보고 펼쳐 보세요.

<details>
<summary>1. 웹 서버를 무상태로 만들어야 하는 이유는?</summary>

어느 서버가 요청을 받아도 결과가 같아야 서버를 자유롭게 늘리고 줄일 수 있기 때문입니다. 세션이 특정 서버에만 있으면 그 서버가 사라질 때 로그인도 풀립니다.
</details>

<details>
<summary>2. 쓰기가 많아 DB가 느리다. 읽기 복제본을 늘리면 해결될까?</summary>

쓰기 자체는 나뉘지 않습니다. 모든 쓰기가 원본으로 가고 복제본에도 똑같이 반영되기 때문입니다. 원본이 읽기까지 맡고 있었다면 그 부담은 덜 수 있습니다. 쓰기가 한계라면 쿼리 개선과 수직 확장을 검토하고, 그래도 부족하면 샤딩을 고려합니다.
</details>

<details>
<summary>3. 글을 저장하고 바로 목록을 열었는데 내 글이 없다. 원인 후보는?</summary>

복제 지연으로 복제본에 아직 글이 없거나, 캐시에 이전 목록이 남아 있을 수 있습니다. 저장 직후에는 원본에서 읽고, 저장할 때 관련 캐시를 지우는 방법이 있습니다.
</details>

<details>
<summary>4. 데이터를 수정할 때 캐시를 먼저 지우고 DB를 바꾸면 왜 위험할까?</summary>

캐시를 지운 뒤 DB가 바뀌기 전에 다른 요청이 들어오면, DB의 옛 값을 읽어 캐시에 다시 넣습니다. 그 뒤 DB가 바뀌어도 캐시에는 만료될 때까지 옛 값이 남을 수 있습니다.
</details>

<details>
<summary>5. 지금 완성된 그림에서 SPOF가 될 만한 곳은?</summary>

한 대만 두면 로드 밸런서, 캐시, 원본 DB, 메시지 큐, 공유 저장소가 모두 SPOF입니다. 각각 여러 대로 구성하고, 한 대가 죽었을 때 넘겨받는 방법을 마련해야 합니다.
</details>

## 참고 자료

강의 자료 「Scale From Zero To Millions Of Users」를 바탕으로 했고, 아래 문서로 내용을 확인했습니다. (확인일: 2026-12-28)

[^pgjson]: [PostgreSQL – JSON Types](https://www.postgresql.org/docs/current/datatype-json.html)
[^alb]: [AWS – What is an Application Load Balancer?](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/introduction.html)
[^elb]: [AWS – How Elastic Load Balancing works](https://docs.aws.amazon.com/elasticloadbalancing/latest/userguide/how-elastic-load-balancing-works.html)
[^asg]: [AWS – Target tracking scaling policies](https://docs.aws.amazon.com/autoscaling/ec2/userguide/as-scaling-target-tracking.html)
[^asglimit]: [AWS – Set scaling limits for your Auto Scaling group](https://docs.aws.amazon.com/autoscaling/ec2/userguide/asg-capacity-limits.html)
[^12f]: [The Twelve-Factor App – Processes](https://12factor.net/processes)
[^mysql]: [MySQL 8.4 – Replication](https://dev.mysql.com/doc/refman/8.4/en/replication.html)
[^cacheaside]: [Azure Architecture Center – Cache-Aside pattern](https://learn.microsoft.com/en-us/azure/architecture/patterns/cache-aside)
[^redis]: [Redis – Key eviction](https://redis.io/docs/latest/develop/reference/eviction/)
[^cfinv]: [Amazon CloudFront – Invalidate files](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/Invalidation.html)
[^sqs]: [Amazon SQS – At-least-once delivery](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/standard-queues-at-least-once-delivery.html)
[^shard]: [Azure Architecture Center – Sharding pattern](https://learn.microsoft.com/en-us/azure/architecture/patterns/sharding)
