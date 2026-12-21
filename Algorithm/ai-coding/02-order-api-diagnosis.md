# 02. 주문 목록 API 장애 분석 (진단하기 유형)

> 프로그래머스 AI 역량평가 체험 문제와 같은 형식으로 만든 예제예요.
> 문제 → 처음 15분 직접 분석 → AI 지시 7회 → 최종 보고서 순서로 따라가요.
> 숫자와 로그는 연습용으로 만든 가상 데이터예요.

## 목차

1. 문제
2. 제공 자료
3. 처음 15분: AI 없이 직접 분석
4. AI와 협업 (지시 7회)
5. 최종 보고서
6. 이 예제에서 가져갈 것

---

## 1. 문제

고객별 주문 목록을 조회하는 API에 문제가 생겼다.

1. **간헐적으로 500 에러**가 발생한다
2. **전체적으로 응답 지연이 늘었고**, DB 부하(쿼리 수, 커넥션, CPU)가 **상승 추세**다

제공된 자료를 LLM과 협업해 분석하고, 아래 섹션을 반드시 포함한 보고서를 작성하라.

- 원인 분석
- 개선안 제시
- 테스트 케이스 제안

AI 어시스턴트 사용 횟수: 10회

---

## 2. 제공 자료

### 2-1. API 스펙

```
GET /api/v1/customers/{customerId}/orders?page=0&size=20
  size 최대 100

200 OK
{
  "grade": "GOLD",            ← 외부 멤버십 API에서 조회
  "content": [
    {
      "orderId": 1,
      "orderedAt": "2026-12-17T09:00:00",
      "status": "DELIVERED",
      "totalAmount": 52000,
      "items": [
        { "productName": "키보드", "quantity": 1, "price": 52000 }
      ]
    }
  ],
  "totalElements": 198402,
  "totalPages": 9921
}
```

호출자는 두 종류예요.
- 일반 고객 앱: 첫 1~2페이지만 봄
- **B2B 고객사의 주문 동기화 배치**: page=0부터 끝까지 순서대로 넘김 (size=100)

### 2-2. 운영 환경

```
Pod 4대, Spring Boot 3 + JPA, MySQL 8 (8 vCPU)
Hikari maximum-pool-size: 10 (Pod당) → 총 40
Hikari connection-timeout: 3000ms
DB max_connections: 200
멤버십 API read-timeout: 5000ms
spring.jpa.open-in-view: 설정 없음 (기본값 true)
```

### 2-3. Grafana: 주간 추세 (평일 평균)

```
주차 | API rps | p95    | p99   | DB CPU | DB QPS | 500/일
W1   | 120     | 210ms  | 0.6s  | 38%    | 5,300  | 3
W2   | 135     | 380ms  | 1.1s  | 52%    | 5,900  | 12
W3   | 150     | 720ms  | 2.4s  | 68%    | 6,600  | 85
W4   | 165     | 1.3s   | 4.8s  | 84%    | 7,300  | 640
```

### 2-4. Grafana: W4 중 하루 (12/17)

```
시각  | rps | 멤버십 p99 | Hikari pending | 500  | DB CPU
08:50 | 150 | 280ms     | 0              | 0    | 78%
09:00 | 190 | 4.6s      | 96             | 212  | 71%
09:20 | 185 | 4.9s      | 110            | 241  | 69%
09:40 | 170 | 310ms     | 0              | 0    | 83%
14:00 | 175 | 3.8s      | 74             | 133  | 72%
14:30 | 160 | 290ms     | 0              | 1    | 82%
```
(Hikari pending은 Pod 4대 합계, 평소 Hikari active는 Pod당 평균 6)

### 2-5. DB 슬로우 쿼리 로그 (long_query_time = 1s)

```
# Query_time: 2.41  Rows_examined: 198,402  Rows_sent: 100
SELECT o.* FROM orders o
WHERE o.customer_id = 10023
ORDER BY o.ordered_at DESC
LIMIT 100 OFFSET 48000;

# Query_time: 1.12  Rows_examined: 198,402  Rows_sent: 1
SELECT COUNT(o.id) FROM orders o
WHERE o.customer_id = 10023;
```

EXPLAIN (첫 번째 쿼리)
```
type: ref   key: idx_orders_customer_id
rows: 198402   Extra: Using filesort
```

### 2-6. 애플리케이션 로그

```
09:12:41.208 WARN  MembershipClient - getGrade took 4812ms
09:12:41.903 ERROR HikariPool-1 - Connection is not available,
             request timed out after 3000ms
             at OrderQueryService.getOrders(...)
```

요청 한 건의 SQL 로그 (show-sql, size=20)
```
select ... from orders where customer_id=? order by ordered_at desc limit ?, ?
select count(o.id) from orders where customer_id=?
select ... from order_item where order_id=?     ← 20번
select ... from product where id=?              ← 22번
(총 44개)
```

### 2-7. 핵심 코드

```java
@Service
@RequiredArgsConstructor
public class OrderQueryService {

    private final OrderRepository orderRepository;
    private final MembershipClient membershipClient;

    @Transactional
    public OrderPageResponse getOrders(Long customerId, Pageable pageable) {
        Page<Order> page = orderRepository
            .findByCustomerIdOrderByOrderedAtDesc(customerId, pageable);

        String grade = membershipClient.getGrade(customerId); // 외부 HTTP

        List<OrderDto> content = page.getContent().stream()
            .map(o -> new OrderDto(
                o.getId(), o.getOrderedAt(), o.getStatus(), o.getTotalAmount(),
                o.getItems().stream()
                    .map(i -> new ItemDto(
                        i.getProduct().getName(), i.getQuantity(), i.getPrice()))
                    .toList()))
            .toList();

        return new OrderPageResponse(
            grade, content, page.getTotalElements(), page.getTotalPages());
    }
}
```
`Order.items`는 `@OneToMany(LAZY)`, `OrderItem.product`는 `@ManyToOne(LAZY)`.

### 2-8. 스키마와 데이터

```
orders     (id PK, customer_id, status, ordered_at, total_amount)
           idx_orders_customer_id (customer_id)
           idx_orders_status (status)
           12,000,000건

order_item (id PK, order_id, product_id, quantity, price)
           idx_order_item_order_id (order_id)
           30,000,000건

product    (id PK, name, ...)   50,000건

고객 30만 명, 평균 주문 40건
B2B 고객 20곳은 고객당 5만~20만 건, 월 8% 증가
```

---

## 3. 처음 15분: AI 없이 직접 분석

### Step 1. 증상을 둘로 나눈다 (2분)

문제가 이미 둘로 나눠 줬어요. **두 증상의 원인이 같다고 가정하지 않는 것**이 첫 번째 포인트예요.

- 증상 A: 간헐적 500 → **"간헐적"이면 특정 시간대나 특정 조건**을 찾는다
- 증상 B: 지연과 DB 부하의 **추세적** 증가 → **"추세"면 시간에 따라 커지는 것**(데이터량)을 찾는다

### Step 2. 자료에서 신호를 뽑는다 (8분)

**증상 A (500)**
- 12/17 표에서 500이 난 시각 = **멤버십 p99가 튄 시각** (09:00, 09:20, 14:00)
- 같은 시각에 **DB CPU는 오히려 떨어짐** (78% → 71%) → DB가 바빠서가 아니라 **요청이 커넥션을 쥔 채 기다리는 중**
- 에러 메시지: `Connection is not available, request timed out after 3000ms` → 커넥션 풀 고갈
- 코드: `@Transactional` 안에서 `membershipClient.getGrade()` 호출 → 외부 호출 동안 커넥션을 잡고 있음
- open-in-view 기본값 true → 요청이 끝날 때까지 커넥션이 반납되지 않음

**증상 B (추세)**
- rps는 W1 → W4에 1.4배인데 DB CPU는 2.2배, p95는 6배 → **요청 수가 아니라 요청당 비용이 커지는 중**
- DB QPS ÷ rps ≈ 44로 일정 → 요청당 쿼리 44개 (SQL 로그와 일치) → **N+1**
- 슬로우 쿼리: 인덱스를 탔는데 `rows 198,402`, `Using filesort` → **`customer_id` 단일 인덱스라 정렬을 못 함**
- `OFFSET 48000` → B2B 동기화 배치가 뒤 페이지로 갈수록 느려짐
- count 쿼리도 매 요청 198,402건을 읽음 → B2B 데이터가 월 8%씩 늘어서 **추세**가 생김

### Step 3. 가설 정리 (3분)

```
A. 500
  H1. 외부 API 호출이 트랜잭션(+OSIV) 안에 있어 커넥션을 오래 점유
      → 멤버십 지연 시 풀 고갈 → 3초 대기 후 500

B. 추세
  H2. 정렬을 못 하는 인덱스 + 깊은 offset → B2B 고객 요청이 무거움
  H3. 매 요청 count 쿼리
  H4. N+1 (요청당 44쿼리)
```

### Step 4. 직접 계산 하나 (2분)

**리틀의 법칙**: 필요한 커넥션 수 = 초당 요청 수 × 커넥션 점유 시간

- Pod당 rps ≈ 165 / 4 ≈ 41
- 평소: 41 × 0.15초 ≈ **6개** → Grafana의 "Pod당 평균 6"과 일치
- 멤버십이 4.8초 걸릴 때: 41 × 5초 ≈ **205개** → 풀은 10개

→ **풀 크기를 늘려서 해결할 수 있는 숫자가 아니다.** 점유 시간을 줄여야 한다.
이 계산이 뒤에서 AI의 틀린 답을 잡는 근거가 돼요.

---

## 4. AI와 협업 (지시 7회)

### 지시 1. H1 검증: 500과 커넥션 점유의 인과

```
[맥락] Spring Boot 3 + JPA, MySQL 8, Pod 4대, Hikari 풀 10(Pod당),
       connection-timeout 3초. open-in-view 설정 없음.
[자료] (2-4 하루 표) (2-6 앱 로그) (2-7 코드)
[내 가설] getOrders가 @Transactional 안에서 외부 멤버십 API를 호출해서
  멤버십이 느릴 때 커넥션을 오래 잡고, 그래서 풀이 고갈되어 500이 난다.
[요청] 이 가설이 맞는지 판단해줘.
  1) 가설을 지지하는 근거와 반박하는 근거를 자료의 시각/줄 단위로
  2) open-in-view가 이 문제에 어떤 영향을 주는지
  3) 내가 놓친 다른 원인 후보
  형식: 근거 표(근거 / 자료 위치 / 지지·반박), 그 아래 결론 3줄
```

**AI 답 요약**
- 지지: 500 시각과 멤버십 p99 일치, 같은 시각 DB CPU 하락, Hikari pending 증가, 에러 메시지
- OSIV: 서비스 트랜잭션이 끝나도 응답이 끝날 때까지 커넥션을 쥐고 있어 점유 시간이 더 늘어남
- 다른 후보: 슬로우 쿼리도 점유 시간을 늘림 (B2B 요청 2.4초)

**내 검증**: 근거가 내가 뽑은 것과 같고, "슬로우 쿼리도 점유 시간을 늘린다"는 연결은 새로 얻었어요. 보고서에 **A와 B가 서로를 키운다**는 문장으로 넣기로 해요.

### 지시 2. H2~H4 검증: 추세의 원인

```
[자료] (2-3 주간 표) (2-5 슬로우 로그 + EXPLAIN) (2-6 SQL 로그) (2-8 스키마)
[내 가설]
  H2. customer_id 단일 인덱스라 ORDER BY ordered_at에서 filesort,
      B2B 고객은 offset이 깊어서 수만~수십만 행을 읽음
  H3. 매 요청 count 쿼리가 같은 범위를 한 번 더 읽음
  H4. items, product lazy 로딩으로 요청당 44쿼리 (N+1)
[요청]
  1) 가설별로 맞는지, 근거는 무엇인지
  2) "rps 1.4배인데 DB CPU 2.2배"를 가장 잘 설명하는 가설은?
  3) 영향이 큰 순서로 순위
  형식: 표(가설 / 판정 / 근거 / 영향 순위)
```

**AI 답 요약**
- H2, H3, H4 모두 맞음
- 추세를 설명하는 건 **H2 + H3**: 데이터가 늘수록 요청당 읽는 행이 늘어남. H4는 요청당 쿼리 수가 일정하니 추세보다는 **기본 부하**
- 순위: H2 > H3 > H4

**내 검증**: QPS/rps가 44로 일정하다는 점과 맞아요. "N+1이 추세의 원인"이라고 쓰면 틀린 보고서가 돼요. **N+1은 부하를 키우지만 추세의 원인은 아니다**라고 구분해서 써야 해요.

### 지시 3. 개선안: 500 (여기서 AI가 틀림)

```
[결론] 500의 원인은 외부 API 호출 중 커넥션 점유로 인한 풀 고갈.
[요청] 개선안을 즉시 / 단기 / 중장기로 나눠서 제안해줘.
  각 안마다 기대 효과와 리스크. 코드는 쓰지 마.
```

**AI 답 (일부)**
> 즉시: Hikari `maximum-pool-size`를 50으로 늘려 풀 고갈을 방지합니다.

**여기서 바로잡아야 해요.** 3장 Step 4의 계산이 근거예요.

```
[반박] 풀 50은 받아들이기 어려워.
  1) Pod 4대 × 50 = 200 = DB max_connections. 다른 서비스가 붙을 자리가 없어.
  2) DB CPU가 이미 84%야. 커넥션이 늘면 DB 동시 실행이 늘어서 더 느려져.
  3) 리틀의 법칙으로 멤버십 지연 시 Pod당 205개가 필요해. 50으로도 못 막아.
  점유 시간을 줄이는 방향으로만 다시 제안해줘.
```

**다시 받은 답 요약**
- 즉시: 외부 호출을 트랜잭션 밖으로 빼기, `open-in-view: false`, 멤버십 timeout을 5초 → 500ms로 줄이고 실패 시 등급 없이 응답(fallback)
- 단기: 멤버십 등급 캐시(등급은 자주 안 바뀜, TTL 10분), 서킷 브레이커
- 중장기: Hikari pending, 외부 API 지연 알림

**이 왕복이 평가에서 가장 점수가 되는 부분이에요.** AI의 답을 근거를 들어 거절하고 방향을 다시 잡았으니까요.

### 지시 4. 개선안: 추세 (또 AI가 틀리기 쉬운 곳)

```
[결론] H2(filesort + 깊은 offset) > H3(count) > H4(N+1)
[제약] API 스펙은 유지. 기존 호출자(앱, B2B 배치)가 깨지면 안 됨.
[요청]
  1) H2용 인덱스 DDL과 그 인덱스가 filesort를 없애는 이유
  2) N+1 해결 방법 2가지 비교. 페이징과 같이 쓸 수 있는지 반드시 포함
  3) count와 깊은 offset을 스펙 유지하면서 줄이는 방법
  형식: 원인별로 (방법 / 효과 / 리스크)
```

**AI 답에서 확인할 것**
- 인덱스: `(customer_id, ordered_at DESC, id)` → 고객 범위 안에서 이미 정렬돼 있어 filesort가 사라짐. 운영 중 추가는 MySQL 8 online DDL로 가능하지만 1,200만 건이라 **트래픽이 적은 시간에**
- N+1: AI가 **`items`를 fetch join + Pageable**을 제안하면 거절해요. 컬렉션 fetch join에 페이징을 붙이면 **전체를 메모리로 가져와서 페이징**(HHH90003004)해요. B2B 고객 20만 건을 메모리로 올리는 셈이에요.
  - 맞는 답: ① `default_batch_fetch_size: 100` 으로 IN 쿼리 묶기 ② 주문 id 페이지를 먼저 조회하고, items + product를 `IN`으로 한 번에 조회 → 요청당 44쿼리가 3~4쿼리로
- count: 스펙에 `totalElements`가 있으니 없앨 수는 없음 → 일반 고객은 인덱스로 충분히 빨라짐, B2B는 count를 캐시(짧은 TTL)
- 깊은 offset: **커버링 인덱스 + 지연 조인**(인덱스만으로 id 100개를 고르고 그 100건만 본 테이블 조회)은 스펙을 안 바꿔요. 커서 방식(`lastOrderedAt`, `lastId`)은 **B2B용 새 파라미터로 추가**하고 기존 page 방식은 유지

### 지시 5. 개선안 검증

```
[개선안] (지시 3, 4 결과 요약)
[요청] 이 개선안을 적용했을 때 새로 생길 수 있는 문제를 찾아줘.
  특히 (1) 응답 결과가 바뀌는 경우 (2) 정렬 안정성 (3) fallback 시 응답 스펙
  형식: 문제 / 발생 조건 / 대응
```

**AI 답 요약**
- 같은 `ordered_at`인 주문이 여러 건이면 페이지 경계에서 순서가 흔들림 → **정렬에 id를 보조 키로** (인덱스에도 id 포함한 이유)
- 멤버십 실패 시 `grade`를 null로 줄지, `"UNKNOWN"`으로 줄지 스펙 확인 필요
- `open-in-view: false`로 바꾸면 컨트롤러나 뷰에서 lazy 로딩하던 곳이 `LazyInitializationException`을 냄 → 전환 전에 확인

### 지시 6. 테스트 케이스

```
[개선안] (최종안 요약)
[요청] 원인마다 "재현 테스트 → 개선 후 검증 테스트" 쌍으로 테스트 케이스를 제안해줘.
  단위/통합/부하 중 어디에 속하는지, 통과 기준(숫자)까지.
  형식: 표(원인 / 테스트 / 종류 / 통과 기준)
```

(결과는 5장 보고서의 테스트 섹션에 정리)

### 지시 7. 보고서 검토

```
[보고서 초안] (5장 초안)
[요청] 읽는 사람이 개발 팀장이라고 가정하고 검토해줘.
  1) 근거 없이 주장한 문장
  2) 원인과 개선안이 1:1로 연결되지 않는 곳
  3) 우선순위가 납득되지 않는 곳
  수정 문장은 제안만 하고 전체를 다시 쓰지는 마.
```

남은 3회는 예비로 둬요.

---

## 5. 최종 보고서

### 요약

- **500**: 주문 조회 트랜잭션 안에서 외부 멤버십 API를 호출해, 멤버십이 느려지는 시간대(09:00, 14:00)에 커넥션 풀이 고갈됨
- **지연·DB 부하 추세**: 정렬을 못 하는 인덱스와 깊은 offset, 매 요청 count 때문에 B2B 고객 데이터가 늘수록 요청당 비용이 커짐. N+1(요청당 44쿼리)이 기본 부하를 키움
- **우선 조치**: 외부 호출 분리와 timeout 단축(500 해소), 복합 인덱스 추가(추세 해소)

### 1. 원인 분석

#### 1-1. 간헐적 500: 외부 API 호출 중 커넥션 점유

| 근거 | 자료 |
|---|---|
| 500 발생 시각 = 멤버십 p99 4초 이상 시각 | Grafana 12/17 |
| 같은 시각 DB CPU는 하락 (78% → 71%) | Grafana 12/17 |
| Hikari pending 최대 110 | Grafana 12/17 |
| `Connection is not available ... 3000ms` | 앱 로그 |
| `@Transactional` 안에서 `getGrade()` 호출 | OrderQueryService |
| open-in-view 기본값 true | 운영 설정 |

- 리틀의 법칙: Pod당 41 rps × 점유 5초 ≈ 커넥션 205개 필요, 풀은 10개
- DB가 바빠서가 아니라 **커넥션이 외부 응답을 기다리며 묶여서** 생긴 문제
- 슬로우 쿼리(최대 2.4초)도 점유 시간을 늘려 고갈을 앞당김

#### 1-2. 지연과 DB 부하 추세

| 원인 | 근거 | 영향 |
|---|---|---|
| 정렬 불가 인덱스 + 깊은 offset | EXPLAIN `Using filesort`, rows 198,402, `OFFSET 48000` | 추세의 주원인 |
| 매 요청 count | 슬로우 로그 1.12초, 같은 범위 재조회 | 추세 |
| N+1 | 요청당 44쿼리, QPS/rps ≈ 44 일정 | 기본 부하 |

- rps 1.4배 대비 DB CPU 2.2배, p95 6배 → 요청 수가 아니라 **요청당 비용 증가**
- B2B 고객 데이터가 월 8% 증가 → 읽는 행이 계속 늘어남
- N+1은 요청당 쿼리 수가 일정해서 추세를 만들지는 않지만 전체 부하를 키움

### 2. 개선안

#### 즉시 (이번 주)

| 조치 | 효과 | 리스크 |
|---|---|---|
| 멤버십 호출을 트랜잭션 밖으로 분리 | 커넥션 점유 0.15초 수준으로 복귀 | 없음 |
| `open-in-view: false` | 응답 끝까지 커넥션 쥐는 문제 제거 | 다른 화면의 lazy 로딩 확인 필요 |
| 멤버십 timeout 5초 → 500ms + fallback | 외부 장애가 500으로 번지지 않음 | `grade` fallback 값 스펙 합의 |
| 인덱스 `(customer_id, ordered_at DESC, id)` | filesort 제거 | 1,200만 건 DDL, 저트래픽 시간에 |

#### 단기 (2주)

| 조치 | 효과 | 리스크 |
|---|---|---|
| items·product를 `IN`으로 묶어 조회 | 요청당 44 → 3~4쿼리 | 없음 |
| 멤버십 등급 캐시 (TTL 10분) | 외부 호출 대부분 제거 | 등급 변경 반영 지연 |
| B2B 고객 count 캐시 | count 부하 제거 | `totalElements` 일시 오차 |
| 커버링 인덱스 + 지연 조인 | 깊은 offset 비용 감소, 스펙 유지 | 쿼리 복잡도 증가 |

#### 중장기

- B2B 동기화용 커서 파라미터(`lastOrderedAt`, `lastId`) 추가, 기존 page 방식 유지
- 멤버십 서킷 브레이커
- 알림: Hikari pending > 0, 슬로우 쿼리 건수, 외부 API p99

#### 하지 않기로 한 것

- **Hikari 풀 크기 증가**: Pod 4 × 50 = DB max_connections 200 도달, DB CPU 84%에서 동시 실행만 늘어남. 리틀의 법칙상 205개가 필요해 효과도 없음
- **items fetch join + 페이징**: 메모리 페이징(HHH90003004)으로 B2B 요청에서 OOM 위험

### 3. 테스트 케이스

| 원인 | 테스트 | 종류 | 통과 기준 |
|---|---|---|---|
| 외부 호출 점유 | 멤버십을 WireMock으로 5초 지연 → 동시 요청 50건 | 통합 | 500 0건, 다른 요청 지연 없음 |
| 외부 호출 점유 | 멤버십 timeout 시 응답 | 통합 | 200 + `grade` fallback 값 |
| 외부 호출 점유 | 요청 중 Hikari active 측정 | 통합 | 외부 호출 구간에서 커넥션 미점유 |
| 인덱스 | B2B 고객(20만 건) 쿼리 EXPLAIN | 통합 | `Using filesort` 없음 |
| 인덱스 | B2B 고객 page 480 (offset 48,000) | 성능 | 200ms 이하 |
| N+1 | 요청 1건의 쿼리 수 (Hibernate Statistics) | 통합 | 4개 이하 |
| 정렬 안정성 | 같은 `ordered_at` 주문 30건, size=20 두 페이지 | 통합 | 중복·누락 0 |
| 회귀 | 개선 전후 같은 고객·페이지 응답 비교 | 통합 | 동일 |
| OSIV 전환 | 주문 관련 전체 API 호출 | 통합 | `LazyInitializationException` 0 |
| 전체 | k6로 200 rps 30분, 멤버십 지연 구간 포함 | 부하 | p95 300ms 이하, 500 0건 |

---

## 6. 이 예제에서 가져갈 것

1. **증상이 둘이면 원인도 둘일 수 있다.** "간헐적"은 시간대를, "추세"는 시간에 따라 커지는 것을 찾는다.
2. **시점을 맞춘다.** 500 시각과 같은 시각에 무엇이 튀었고 무엇이 떨어졌는지. DB CPU가 떨어진 게 결정적 단서였어요.
3. **비율을 본다.** rps 대비 CPU, QPS ÷ rps. 비율이 일정하면 요청당 구조 문제, 비율이 커지면 요청당 비용 증가.
4. **리틀의 법칙 한 줄**이 "풀 크기 늘리기"라는 AI의 증상 처방을 막아 준다.
5. **인덱스가 있어도 느릴 수 있다.** EXPLAIN의 `rows`와 `Using filesort`를 본다.
6. **N+1 해결책이 페이징과 같이 쓰일 때**는 컬렉션 fetch join을 의심한다.
7. **스펙은 지키고**, 스펙 변경이 필요한 개선은 새 파라미터 추가나 중장기안으로 둔다.
8. 보고서에는 **하지 않기로 한 것**도 이유와 함께 쓴다. 검토했다는 증거가 돼요.

### 실무 경험과 연결

> 그룹웨어 대화 API(고객사당 연 5천만 건)의 count 쿼리 부하를 id 기반 Slice로 해결한 경험이 이 문제의 H3·깊은 offset과 같은 구조예요.
> 보고서의 "B2B 커서 파라미터" 안에 그 경험을 근거로 한 줄 붙일 수 있어요.
