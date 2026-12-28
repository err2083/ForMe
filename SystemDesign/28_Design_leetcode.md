# 28. 온라인 코딩 채점 시스템 설계 (Design LeetCode)

> **한 줄 요약**: 남이 짠 코드는 **격리된 일회용 환경**에서 돌리고, 몰리는 제출은 **큐**에 줄 세우고, 순위표는 **Redis Sorted Set**으로 보여 준다.

문제 목록을 보여 주는 일은 평범한 웹 서비스입니다. 이 장이 특별한 이유는 **모르는 사람이 보낸 코드를 우리 서버에서 실행해야 한다**는 점입니다. 여기에 대회가 열리면 제출과 순위 조회가 한꺼번에 몰립니다. `➕ 보충` 표시는 강의 자료에 없어 공식 문서나 일반적인 설계 방법으로 덧붙인 내용입니다.

## 한눈에 보기

| 순서 | 풀어야 할 문제 | 답 | 새로 생기는 고민 |
|:---:|---|---|---|
| 1 | 사용자 코드가 서버를 망가뜨릴 수 있다 | 컨테이너로 격리 | 무한 루프, 자원 독점, 탈출 |
| 2 | 격리해도 자원을 다 써 버린다 | 시간, CPU, 메모리, 프로세스 수 제한 | – |
| 3 | 순위 집계 SQL이 느리다 | 결과를 캐시 | 만료 순간 DB로 몰린다 |
| 4 | 캐시를 통째로 고치면 느리고 값을 잃는다 | Redis Sorted Set | DB와 Redis가 어긋난다 |
| 5 | DB와 Redis를 따로 쓰다 한쪽만 성공한다 | CDC로 DB 변경을 전달 | 같은 이벤트가 두 번 온다 |
| 6 | 마감 직전 제출이 몰린다 | 큐 + 채점 워커 | 결과를 어떻게 알려 줄까 |
| 7 | 사용자가 결과를 모른다 | 1~2초마다 물어보기 (폴링) | 조회 요청이 늘어난다 |

---

## 1. 요구사항

**기능**

1. 문제 목록을 본다
2. 문제 하나를 열고 코드를 작성한다
3. 코드를 제출하고 결과를 받는다
4. 대회를 열고 실시간 순위표를 보여 준다

**비기능**

| 항목 | 내용 |
|---|---|
| 가용성 우선 | 순위표가 몇 초 늦더라도 서비스는 계속 동작한다 |
| 보안과 격리 | 사용자 코드가 우리 시스템을 건드리지 못한다 |
| 확장성 | 10만 명이 참가하는 대회를 견딘다 |
| 신선도 | 순위표가 거의 실시간으로 바뀐다 (2~5초면 충분) |

**대회 규칙 (강의의 가정)**: 90분, 10문제, 최대 10만 명. 많이 푼 사람이 이기고, 같으면 먼저 끝낸 사람이 이깁니다.

> ➕ **보충: 실제 LeetCode는 조금 다릅니다.** 확인한 주간 대회(451회, 532회)는 90분에 **4문제**이고, 문제마다 점수가 다릅니다.[^lccontest] 틀린 제출 하나에 벌점 5분이 붙는데, 결국 맞힌 문제에만 적용됩니다.[^lcpenalty] 이 장은 강의의 단순한 규칙을 씁니다.

> ➕ **보충: 가용성을 고르더라도 잃으면 안 되는 것이 있습니다.** 강의는 "트랜잭션, 잠금, 엄격한 ACID가 없다"고 하는데, 이는 순위표처럼 **늦어도 되는 화면**에 맞는 말입니다. "접수됨"이라고 답한 제출은 사라지면 안 됩니다. 대회의 **최종 순위**도 정확해야 합니다.

## 2. 규모 추정

강의가 준 숫자는 하루 사용자 5만 명(전체 계정 500만), 문제 3,000개, 대회 최대 동시 접속 10만 명입니다. 동시 접속이 하루 사용자보다 많으므로, 5만 명은 **평소**, 10만 명은 **대회 날**로 이해해야 앞뒤가 맞습니다.

➕ 강의에는 계산이 없어 아래는 **가정**을 더해 직접 구했습니다. 한 사람이 3문제를 2번씩 제출하고, 채점 하나가 2초 걸리고, 코드 하나가 10KB라고 둡니다.

| 알고 싶은 것 | 계산 | 결과 |
|---|---|---:|
| 대회 전체 제출 | 10만 × 3 × 2 | 60만 건 |
| 평균 제출 속도 | 60만 ÷ 5,400초 | 초당 약 111건 |
| 평균 동시 채점 | 111 × 2초 | 약 222개 |
| 1분에 10만 건이 몰리면 | 10만 ÷ 60초 | 초당 약 1,667건 |
| 그때 필요한 동시 채점 | 1,667 × 2초 | **약 3,333개** |
| 순위표 조회 (3초마다) | 10만 ÷ 3초 | **초당 약 3만 3,000건** |
| 저장할 코드 | 60만 × 10KB | 약 6GB |

숫자가 알려 주는 것은 세 가지입니다.

1. **저장 용량은 문제가 아닙니다.** 샤딩부터 꺼낼 이유가 없습니다.
2. **마감 직전은 평균의 15배입니다.** 평균에 맞추면 밀리고, 최고치에 맞추면 대부분 놀게 됩니다.
3. **제출보다 순위표 조회가 훨씬 많습니다.** 조회마다 DB를 집계하면 버틸 수 없습니다.

## 3. 데이터와 API

| 데이터 | 내용 |
|---|---|
| User | 사용자 |
| Problem | `id`, `name`, `difficulty`, `category` |
| Submission | 제출한 코드와 결과 |
| Competition | `id`, `startTime`, `endTime`, `problems[]` |
| Leaderboard | 제출을 집계한 순위. 원본이 아니라 **계산해서 얻는 값** |

| 기능 | API |
|---|---|
| 문제 목록 | `GET /problems?category&difficulty&page&size` |
| 문제 상세 | `GET /problems/{problemId}` |
| 제출 | `POST /problems/{problemId}/submit` (코드, 언어, 대회면 `competitionId`) |
| 결과 확인 | `GET /submission/{id}/check` (7번에서 추가) |
| 순위표 | `GET /leaderboard/{competitionId}?page&size` |

> ➕ **보충: 제출에 필요한 값**
> - 강의의 제출 객체에는 `competitionId`, `problemId`, `userId`만 있습니다. 뒤에 나오는 순위 계산에는 **제출 시각(`submittedAt`)과 결과(`status`)** 도 필요합니다.
> - `submittedAt`은 **서버가 제출을 받은 시각**으로 정합니다. 채점이 끝난 시각을 쓰면 줄을 오래 선 사람이 손해를 봅니다.
> - 누가, 언제 제출했는지는 브라우저가 보낸 값을 믿지 않습니다. 로그인 정보와 서버 시각을 쓰고, 대회 참가자인지와 시간 안인지도 서버가 확인합니다.

## 4. 단순하게 시작하기

처음에는 API 서버와 DB만 둡니다. 강의가 짚는 흔한 실수는 리뷰, 답글, 관리자 도구처럼 **요구하지 않은 기능까지 설계하는 것**입니다. DB는 PostgreSQL과 DynamoDB 모두 괜찮습니다. 이 규모에서는 DB 종류가 핵심이 아닙니다.

![브라우저가 API 서버에 요청하고 서버가 DB와 격리된 실행 환경을 쓰는 구조](images/28/01-basic.png)

단, **코드 실행만은 처음부터 떼어 놓습니다.** 단순하게 시작하자는 원칙의 예외입니다. 설계를 진행하는 순서는 [3. 시스템 디자인 프레임워크](3_System_design_framework.md)를 참고하세요.

---

## 5. 남의 코드를 안전하게 실행하기

### 5-1. 왜 격리해야 할까

API 서버에서 사용자 코드를 바로 돌리면, 그 코드는 **API 서버가 할 수 있는 일을 다 할 수 있습니다.** DB 비밀번호를 읽어 데이터를 지우거나, 서버를 멈추거나, 암호화폐를 채굴할 수 있습니다.

그래서 코드는 **샌드박스**에서 실행합니다. 안에서 무슨 짓을 해도 밖에 영향을 주지 못하게 막은 공간입니다.

### 5-2. 어디서 실행할까

| | 가상 머신 (VM) | 컨테이너 (Docker 등) | 서버리스 (AWS Lambda 등) |
|---|---|---|---|
| 장점 | 격리가 강하다 | 가볍고 빨리 뜬다. 언어별로 나누기 쉽다 | 서버 관리가 없고 자동으로 늘어난다 |
| 단점 | 무겁고, 보통 느리게 뜨고, 비싸다 | 직접 관리해야 한다 | 처음 뜰 때 느리다(콜드 스타트). 동시 실행 한도가 있다 |

강의는 컨테이너를 기본으로 고릅니다.

> ➕ **보충: 컨테이너는 VM보다 벽이 얇습니다.** 일반적인 컨테이너는 서버의 운영체제 커널을 함께 씁니다. 커널에 취약점이 있으면 컨테이너 밖으로 빠져나올 수 있습니다. Kubernetes 문서도 컨테이너의 격리가 VM보다 약하다고 설명하고, 믿을 수 없는 코드에는 더 강한 격리를 권합니다.[^k8smt]
>
> | 도구 | 방식 |
> |---|---|
> | gVisor | 컨테이너마다 별도의 애플리케이션 커널을 끼워, 호스트 커널에 바로 닿지 않게 한다[^gvisor] |
> | Firecracker | 아주 작은 VM. 공식 사이트 기준 125ms 안에 부팅한다[^firecracker] |
> | AWS Fargate | 작업(task)마다 커널을 따로 쓴다[^fargate] |
>
> "VM은 느리다"도 항상 맞지는 않는 셈입니다.

> ➕ **보충: Lambda를 고른다면**
> - 강의가 단점으로 든 실행 시간 제한은 현재 최대 30분입니다.[^lambdalimit] 몇 초짜리 채점에는 걸림돌이 아닙니다.
> - 더 중요한 것은 **동시 실행 한도**입니다. 계정 기본값이 리전당 1,000개라[^lambdascale] 앞에서 구한 3,333개를 돌리려면 미리 늘려 달라고 요청해야 합니다.
> - 콜드 스타트는 실행 환경을 미리 띄워 두는 Provisioned Concurrency로 줄입니다.[^lambdapc]
> - Lambda는 실행 환경을 재사용합니다.[^lambdaenv] 앞사람이 남긴 파일을 뒷사람이 볼 수 있으므로, 사용자별로 환경을 나누는 테넌트 격리 모드 등을 검토합니다.[^lambdatenant]

### 5-3. 가둬도 남는 위험

컨테이너는 기본적으로 자원 제한이 **없습니다.**[^dockerres] `while(true)` 한 줄이 CPU를 계속 차지할 수 있으므로 하나씩 막습니다.

| 위험 | 대응 | Docker에서는 |
|---|---|---|
| 끝나지 않는 코드 | 시간 제한 (예: 5초) | 실행하는 쪽이 시간을 재고 강제 종료 |
| CPU, 메모리 독점 | 자원 제한 | `--cpus`, `--memory` |
| 프로세스를 끝없이 만드는 코드 (fork bomb) | ➕ 프로세스 수 제한 | `--pids-limit` |
| 파일 변조 | 읽기 전용 파일 시스템 + 임시 폴더 `/tmp` | `--read-only`, `--tmpfs /tmp` |
| 외부나 내부망 접속 | 네트워크 차단 | `--network none` |
| 위험한 시스템 콜 | seccomp로 거르기 | 기본 프로필이 300여 개 중 약 44개를 막는다[^seccomp] |

> **강의와 다르게 쓴 점**
> - 강의는 fork bomb의 대응으로 CPU와 메모리 제한을 듭니다. 프로세스 **수**가 문제이므로 `--pids-limit`도 필요합니다.
> - 강의의 "VPC-bound"는 VPC(가상 사설망) 안에 둔다는 뜻인데, 그것만으로는 **같은 VPC의 DB나 내부 API** 접근이 막히지 않습니다. 채점에는 네트워크가 필요 없으니 아예 끊는 편이 확실합니다.

### 5-4. 채점은 밖에서

![채점 워커가 일회용 샌드박스에 코드와 입력값을 넣고 출력을 받아 비교하는 흐름](images/28/02-sandbox.png)

> ➕ **보충: 그림에서 눈여겨볼 네 가지**
> 1. **워커와 샌드박스는 권한이 다릅니다.** DB에 접근하는 쪽은 워커입니다. 샌드박스에는 비밀번호도 네트워크도 없습니다.
> 2. **정답은 샌드박스에 넣지 않습니다.** 넣으면 사용자 코드가 읽어서 그대로 출력할 수 있습니다. 비교는 밖에서 합니다.
> 3. **한 번 쓰고 버립니다.** 재사용하면 앞 제출의 파일이나 프로세스가 남을 수 있습니다. 빈 샌드박스를 미리 띄워 두면 시작 시간도 줄어듭니다.
> 4. **출력 크기도 제한합니다.** 무한히 출력하는 코드는 워커의 메모리와 디스크를 채웁니다.

---

## 6. 실시간 순위표

### 6-1. SQL로 계산하기

가장 단순한 방법은 요청이 올 때마다 제출 기록을 집계하는 것입니다. 강의의 SQL은 이렇습니다(`COUNT` 오타는 고쳤습니다).

```sql
SELECT userId, COUNT(*) AS passedCount,
       MIN(submittedAt) AS firstCompletionTime
FROM submissions
WHERE competitionId = ? AND passed = true
GROUP BY userId
ORDER BY passedCount DESC, firstCompletionTime ASC;
```

> **강의와 다른 점: 이 SQL은 순위를 잘못 매깁니다.** 예제 데이터를 넣고 실행해 확인했습니다.
>
> | 사용자 | 정답 제출 | 강의 SQL | 맞는 순위 |
> |:---:|---|:---:|:---:|
> | A | 1번 5분, 2번 80분 | 2위 | 2위 |
> | B | 1번 10분, 2번 20분 | 3위 | **1위** |
> | C | 1번만 세 번 (1, 2, 3분) | **1위** | 3위 |
>
> - `COUNT(*)`는 **제출 수**를 셉니다. 같은 문제를 다시 맞히면 점수가 올라가 C가 1위가 됩니다.
> - `MIN(submittedAt)`은 **첫 문제를 푼 시각**입니다. "먼저 끝낸 사람"을 가리려면 **마지막 문제를 처음 맞힌 시각**이 필요합니다. LeetCode도 이 시각에 벌점을 더해 씁니다.[^lcpenalty]

고친 SQL은 문제별로 처음 맞힌 시각을 먼저 구합니다.

```sql
WITH solved AS (
  SELECT user_id, problem_id, MIN(submitted_at) AS solved_at
  FROM submissions
  WHERE competition_id = ? AND status = 'ACCEPTED'
  GROUP BY user_id, problem_id
)
SELECT user_id, COUNT(*) AS passed_count, MAX(solved_at) AS finished_at
FROM solved
GROUP BY user_id
ORDER BY passed_count DESC, finished_at ASC
LIMIT 50;
```

**새 고민**: 수십만 건을 집계하는 쿼리를 초당 3만 번 돌릴 수는 없습니다.

### 6-2. 결과를 캐시하기

집계 결과를 Redis에 JSON으로 저장하고 10초 뒤 만료시킵니다. 그런데 만료되는 순간이 문제입니다.

![캐시가 만료된 순간 많은 요청이 DB 집계로 몰리는 순서](images/28/03-cache-expire.png)

강의는 "운 나쁜 첫 사용자"가 느려진다고 설명합니다. 요청이 많으면 첫 사용자의 집계가 끝나기 전에 온 **모든 요청**이 DB로 갑니다. 이렇게 한꺼번에 몰리는 현상을 **thundering herd**라고 합니다.

**개선 1. 작업이 10초마다 미리 갱신합니다.** 사용자는 항상 캐시만 읽습니다. 단순해서 좋은 출발점이지만, 최대 10초 늦고 제출이 없어도 집계를 돌립니다.

> ➕ **보충**: 갱신 작업이 죽었을 때 캐시까지 만료되면 다시 DB로 몰립니다. 만료 시간을 갱신 주기보다 훨씬 길게 두고, 캐시가 비어도 **사용자 요청이 직접 집계하지 않게** 합니다. 오래된 순위표가 멈춘 서비스보다 낫습니다.

**개선 2. 정답이 나올 때마다 캐시의 JSON을 고칩니다.** 하지만 전체를 읽고, 고치고, 다시 써야 합니다.

![두 워커가 같은 순위표를 읽고 각각 저장해 한쪽 변경이 사라지는 순서](images/28/04-lost-update.png)

> **강의와 다른 점**: 슬라이드는 이 방법을 "빠르다, O(1)"이라고 하면서 바로 아래에 "데이터가 크면 느리다"고 적습니다. 참가자 N명의 JSON을 통째로 읽고 쓰므로 **O(N)** 이 맞습니다.

### 6-3. Redis Sorted Set (권장)

**Sorted Set**은 값마다 점수를 붙이고 항상 점수 순으로 정렬해 두는 자료구조입니다. 한 사람의 점수만 바꾸면 되므로, 다른 사람의 점수를 덮어쓰지 않습니다.

| 하는 일 | 명령 | 비용 |
|---|---|---|
| 점수 저장 | `ZADD leaderboard:42 2997600 user:7` | O(log N) |
| 1~50위 보기 | `ZRANGE leaderboard:42 0 49 REV WITHSCORES` | O(log N + M), M은 가져오는 개수[^zrange] |
| 내 순위 보기 | `ZREVRANK leaderboard:42 user:7` (0부터 시작) | O(log N)[^zrevrank] |

**점수 하나에 두 기준을 담기.** 강의는 "맞힌 수 + 시간 요소"라고만 합니다.

> ➕ **보충: 식으로 쓰면** `점수 = 맞힌 수 × 1,000,000 − 걸린 시간(초)` 입니다.
>
> | 사용자 | 맞힌 수 | 걸린 시간 | 점수 |
> |:---:|:---:|:---:|---:|
> | A | 3 | 2,400초 | 2,997,600 |
> | B | 3 | 3,000초 | 2,997,000 |
> | C | 2 | 600초 | 1,999,400 |
>
> - 대회는 최대 5,400초이므로 시간이 아무리 길어도 한 문제의 차이(100만)를 뒤집지 못합니다.
> - 시간은 **빼야** 합니다. 더하면 오래 걸린 사람이 위로 갑니다.
> - Redis 점수는 2<sup>53</sup>까지의 정수를 정확히 담으므로 이 크기는 안전합니다.[^zadd]
> - 점수가 같으면 Redis는 이름의 사전 순으로 정렬합니다.[^zadd] 공동 순위로 보여 주려면 나보다 점수가 높은 사람 수에 1을 더합니다.

### 6-4. 브라우저에는 어떻게 보낼까

강의는 **3초마다 다시 묻는 폴링**을 권합니다. 브라우저가 Redis에 직접 붙는 것은 아니고, API 서버가 대신 조회합니다.

| | 폴링 | WebSocket, SSE |
|---|---|---|
| 서버 | 연결을 기억하지 않아 단순하다 | 열린 연결을 계속 관리한다 |
| 지연 | 최대 몇 초 | 거의 바로 |
| 이 장에서 | 2~5초 늦어도 되므로 충분 | 과한 설계가 되기 쉽다 |

> ➕ **보충**: 모두가 보는 1페이지는 API 서버가 1초쯤 메모리에 들고 있으면 됩니다. 초당 3만 건이 와도 Redis에는 서버 한 대당 초당 한 번 정도만 갑니다.

연결 방식의 자세한 비교는 [16. 채팅 시스템](16_Design_a_chat_system.md)에 있습니다.

### 6-5. DB와 Redis가 어긋나면

**문제**: 워커가 DB에 "정답"을 저장한 직후 죽으면 Redis는 옛 점수로 남습니다.

**해결**: 워커는 **DB에만** 씁니다. DB의 변경 기록을 읽어 다른 시스템에 전달하는 **CDC(Change Data Capture)** 가 Redis를 갱신합니다. 도구로는 Debezium, PostgreSQL 논리 복제, DynamoDB Streams가 있습니다.

![DB 변경이 CDC와 Kafka를 거쳐 Redis 순위표에 반영되는 구조](images/28/05-cdc.png)

Redis가 잠시 죽어도 이벤트는 Kafka에 남아 있어, 살아난 뒤 이어서 처리할 수 있습니다.

> ➕ **보충: "자동 복구"가 되려면 조건이 있습니다**
> - **성공한 뒤에만 읽음 처리합니다.** Redis 저장에 실패했는데 다음 이벤트로 넘어가면 그 점수는 빠집니다.
> - **여러 번 처리해도 같아야 합니다.** 장애 뒤에는 같은 이벤트가 다시 올 수 있습니다.[^debezium] 점수를 "+1" 하지 말고, DB에서 그 사용자의 점수를 **다시 계산해 덮어씁니다.** 재채점으로 점수가 내려갈 때도 맞습니다.
> - **같은 사용자의 이벤트는 순서대로 처리합니다.** Kafka 메시지 키를 사용자 ID로 두면 됩니다.
> - **Redis 데이터가 통째로 사라지면** DB를 집계해 새로 만듭니다. Kafka는 정해 둔 기간만 이벤트를 보관합니다.[^kafka]

> ➕ **보충: 최종 순위는 따로 확정합니다.** 대회가 끝나도 큐에는 채점할 제출이 남아 있습니다. 화면에는 "집계 중"으로 표시하고, 모두 채점한 뒤 **DB에서 다시 계산**해 확정합니다. 실제 LeetCode도 테스트 케이스에 문제가 있으면 재채점하고, 최종 판정으로 순위를 계산합니다.[^lcrule]

---

## 7. 마감 직전, 제출이 몰릴 때

로드 밸런서를 두고 API 서버를 늘리는 것은 기본입니다. 진짜 문제는 **코드를 돌릴 컨테이너가 모자라는 것**입니다. 이때 제출을 버리면 순위가 틀리고 사용자는 화가 납니다.

### 7-1. 세 가지 방법

| 방법 | 장점 | 한계 |
|---|---|---|
| 미리 늘리기 | 예측이 맞으면 잘 버틴다 | 많이 잡으면 낭비, 적게 잡으면 유실 |
| 자동으로 늘리기 (ECS + Fargate, Kubernetes HPA) | 평소 효율이 좋다 | 1분에 10만 건 같은 급증에는 늦다 |
| **큐에 쌓고 처리하기 (권장)** | 몰려도 버리지 않고 줄을 세운다 | 결과가 늦게 나온다 |

자동 확장이 늦는 이유는 부하가 **오른 뒤에** 반응하기 때문입니다. HPA는 기본 15초마다 지표를 확인하고,[^hpa] 컨테이너가 뜨는 시간도 필요합니다.

> ➕ **보충: 큐가 있어도 미리 늘려야 합니다.** 앞의 가정에서 워커가 채점을 1,000개씩 동시에 한다면 초당 500건을 처리합니다. 1분에 10만 건이 오면 3만 건을 처리하고 7만 건이 남아, 마지막 사람은 **약 140초**를 기다립니다. 큐는 유실을 막을 뿐 처리 속도를 높여 주지 않습니다. 대회 시각은 미리 아니까 **시작 전에 워커를 늘려 두고**, 자동 확장은 CPU보다 **큐에 쌓인 개수**를 기준으로 합니다.

### 7-2. 제출하고 결과 받기

![제출을 큐에 넣고 바로 응답한 뒤 브라우저가 결과를 반복해서 확인하는 순서](images/28/06-async-submit.png)

서버는 제출을 받자마자 응답합니다. 이 응답은 "정답"이 아니라 **"접수됨"** 이라는 뜻입니다(HTTP 상태 코드로는 `202 Accepted`가 어울립니다). 브라우저는 `GET /submission/{id}/check`를 1~2초마다 불러 결과를 확인합니다.

강의는 LeetCode도 `/check`를 3초마다 부른다고 소개합니다. `/check`를 반복해서 부른다는 점은 외부 개발자의 글에서 확인했지만,[^lccheck] **3초라는 간격은 확인하지 못했습니다.**

> ➕ **보충: DB에 먼저 저장하고 큐에는 ID만 넣습니다**
> - `/check`가 DB를 보므로 "대기 중" 기록이 먼저 있어야 합니다.
> - DB 저장 직후 서버가 죽으면 큐에 안 들어간 제출이 남습니다. 오래된 "대기 중"을 찾아 다시 넣거나 **아웃박스 패턴**을 씁니다. 자세한 설명은 [10. 마이크로서비스](10_Design_microservices.md)에 있습니다.
> - 결과를 볼 때는 **본인의 제출인지** 확인합니다.

### 7-3. 실패하면 다시 하기

![제출 상태가 대기 중, 채점 중, 결과 확정 또는 시스템 오류로 바뀌는 흐름](images/28/07-status.png)

**재시도할 실패와 아닌 실패를 구분해야 합니다.**

| 상황 | 의미 | 처리 |
|---|---|---|
| 오답, 시간 초과, 실행 오류 | 사용자 코드의 결과 | 결과로 저장한다. **재시도하지 않는다** |
| 워커나 서버가 죽음 | 우리 쪽 장애 | 다시 채점한다 |
| 계속 실패함 | 원인을 봐야 함 | DLQ(실패 메시지를 따로 모으는 큐)로 옮긴다 |

> ➕ **보충: SQS를 쓴다면**
> - 워커가 꺼낸 메시지는 잠시 숨겨지고, 지우지 않으면 다시 나타납니다. 이 시간(visibility timeout)의 기본값은 30초입니다.[^sqsvis] **채점 시간보다 길게** 잡아야 채점 중인 제출을 다른 워커가 또 가져가지 않습니다.
> - 같은 메시지가 두 번 올 수 있습니다.[^sqsdup] 이미 결과가 확정된 제출이면 건너뜁니다.
> - 몇 번 실패하면 DLQ로 보낼지는 `maxReceiveCount`로 정합니다.[^sqsdlq]
> - 대회용 큐와 평소 연습용 큐를 나누면, 연습 제출 때문에 대회 채점이 밀리지 않습니다.

> ➕ **보충: 대회 시작 순간도 몰립니다.** 10만 명이 동시에 문제를 엽니다. 문제 본문은 바뀌지 않으므로 캐시에 두되, **시작 전에는 내려 주지 않습니다.** 한 사람이 제출을 반복하는 것은 [5. 처리율 제한 장치](5_Design_a_rate_limiter.md)로 막습니다.

---

## 면접에서는 어디까지

강의가 정리한 기대 수준입니다.

| 주제 | 미들 | 시니어 |
|---|---|---|
| 코드 실행 | Docker나 Lambda로 격리, 시간 제한 | 자원 제한, 네트워크 차단, 보안 경계까지. Lambda면 콜드 스타트 대응 |
| 순위표 | 느린 쿼리를 알아채고 주기적으로 캐시 갱신 | 먼저 문제를 짚고 Sorted Set 제안 |
| 급증 | 미리 늘리기, 자동 확장, 큐 중 제시 | 큐를 먼저 제안 |

## 헷갈리기 쉬운 점

| 헷갈리는 것 | 정리 |
|---|---|
| 컨테이너에 넣으면 안전하다? | 기본값에는 자원 제한이 없고 커널도 함께 쓴다. 제한을 따로 걸어야 한다 |
| 시간 초과가 나면 재시도? | 사용자 코드의 결과다. 재시도는 우리 쪽 장애일 때만 한다 |
| 큐를 두면 빨라진다? | 버리지 않을 뿐이다. 속도는 워커 수가 정한다 |
| 큐와 Kafka가 둘 다 필요한가? | 제출 큐는 **할 일**을 나누고, CDC용 Kafka는 **바뀐 사실**을 전달한다. 역할이 다르다 |
| Redis 순위표가 원본이다? | 원본은 DB의 제출 기록이다. Redis는 언제든 다시 만들 수 있다 |
| "실시간"이면 WebSocket? | 몇 초 늦어도 되면 폴링이 단순하다 |

## 완성된 그림

![제출 큐, 채점 워커, 샌드박스, CDC, 순위표를 합친 전체 구조](images/28/08-overview.png)

1. 제출을 받으면 DB에 "대기 중"으로 저장하고 큐에 ID를 넣은 뒤 바로 응답합니다.
2. 채점 워커가 일회용 샌드박스에서 코드를 돌리고, 결과를 DB에 저장합니다.
3. 브라우저는 `/check`로 결과를 확인합니다.
4. DB 변경은 CDC와 Kafka를 거쳐 Redis 순위표에 반영됩니다.
5. 순위표 조회는 Redis에서 바로 응답합니다.

문제 캐시, 로그인, 모니터링은 그림을 단순하게 하려고 뺐습니다. 10만 명 규모가 아니라면 CDC와 Kafka 없이 **10초마다 캐시를 갱신하는 방법**으로도 충분할 수 있습니다.

## 복습 질문

먼저 답해 보고 펼쳐 보세요.

<details>
<summary>1. Docker 컨테이너에서 실행하는데도 추가로 막아야 하는 것은?</summary>

실행 시간, CPU, 메모리, 프로세스 수, 파일 쓰기, 네트워크, 위험한 시스템 콜입니다. 컨테이너는 기본적으로 자원 제한이 없습니다. 또 커널을 함께 쓰므로 더 강한 격리가 필요하면 gVisor나 Firecracker를 검토합니다.
</details>

<details>
<summary>2. 순위 집계에서 COUNT(*)와 MIN(submittedAt)을 쓰면 왜 틀릴까?</summary>

`COUNT(*)`는 같은 문제를 여러 번 맞힌 것도 모두 셉니다. `MIN(submittedAt)`은 첫 문제를 푼 시각이라 "먼저 끝낸 사람"을 가리지 못합니다. 문제별로 처음 맞힌 시각을 구한 뒤, 그 개수와 가장 늦은 시각을 써야 합니다.
</details>

<details>
<summary>3. 순위표를 JSON 하나로 캐시하지 않고 Sorted Set을 쓰는 이유는?</summary>

JSON은 한 명의 점수만 바뀌어도 전체를 읽고 다시 써야 해서 느립니다. 두 워커가 동시에 고치면 한쪽 변경이 사라질 수도 있습니다. Sorted Set은 한 사람의 점수만 바꾸고, 정렬과 순위 조회도 지원합니다.
</details>

<details>
<summary>4. 큐를 두었는데 마감 직전 제출한 사람이 몇 분째 "대기 중"이다. 무엇을 봐야 할까?</summary>

들어오는 속도보다 워커의 처리 속도가 느린 것입니다. 큐에 쌓인 개수와 워커 수를 확인하고 워커를 늘립니다. 대회처럼 시각을 아는 급증은 미리 늘려 둡니다. 큐에는 없는데 DB만 "대기 중"이라면 큐에 넣기 전에 서버가 죽었을 수 있으므로 다시 넣어야 합니다.
</details>

<details>
<summary>5. 순위표 워커가 이벤트마다 점수를 1씩 더하면 어떤 문제가 생길까?</summary>

장애 뒤 같은 이벤트가 다시 오면 점수가 두 번 올라갑니다. DB에서 그 사용자의 점수를 다시 계산해 덮어쓰면 몇 번을 처리해도 결과가 같습니다.
</details>

## 참고 자료

강의 자료 「Leetcode System Design」을 바탕으로 했고, 아래 문서로 내용을 확인했습니다. (확인일: 2026-12-28)

[^lccontest]: [LeetCode – Weekly Contest 451](https://leetcode.com/contest/weekly-contest-451/), [Weekly Contest 532](https://leetcode.com/contest/weekly-contest-532/)
[^lcpenalty]: [LeetCode Help Center – What does the Finish/Penalty Time column mean in the ranking?](https://support.leetcode.com/hc/en-us/articles/360011984773-What-does-the-Finish-Penalty-Time-column-mean-in-the-ranking) (자동 조회가 막혀 검색 결과에 나온 본문으로 확인)
[^lcrule]: [LeetCode – New Contest Rule (Updated in Sep 2024)](https://leetcode.com/discuss/post/951105/)
[^lccheck]: [Junhyuk Han – Building the LeetCode Submission Saver Chrome Extension](https://junhyukhan.github.io/posts/leetcode-submission-saver) (공식 문서가 아닌 개인 개발자의 글)
[^k8smt]: [Kubernetes – Multi-tenancy (Sandboxing containers)](https://kubernetes.io/docs/concepts/security/multi-tenancy/)
[^gvisor]: [gVisor – What is gVisor?](https://gvisor.dev/docs/)
[^firecracker]: [Firecracker](https://firecracker-microvm.github.io/)
[^fargate]: [Amazon ECS – AWS Fargate](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/AWS_Fargate.html)
[^lambdalimit]: [AWS Lambda – Quotas](https://docs.aws.amazon.com/lambda/latest/dg/gettingstarted-limits.html)
[^lambdascale]: [AWS Lambda – Understanding function scaling](https://docs.aws.amazon.com/lambda/latest/dg/lambda-concurrency.html)
[^lambdapc]: [AWS Lambda – Provisioned concurrency](https://docs.aws.amazon.com/lambda/latest/dg/provisioned-concurrency.html)
[^lambdaenv]: [AWS Lambda – Execution environment lifecycle](https://docs.aws.amazon.com/lambda/latest/dg/lambda-runtime-environment.html)
[^lambdatenant]: [AWS Lambda – Tenant isolation](https://docs.aws.amazon.com/lambda/latest/dg/tenant-isolation.html)
[^dockerres]: [Docker – Resource constraints](https://docs.docker.com/engine/containers/resource_constraints/). 표의 옵션은 [docker container run](https://docs.docker.com/reference/cli/docker/container/run/)에서 확인
[^seccomp]: [Docker – Seccomp security profiles](https://docs.docker.com/engine/security/seccomp/)
[^zrange]: [Redis – ZRANGE](https://redis.io/docs/latest/commands/zrange/)
[^zrevrank]: [Redis – ZREVRANK](https://redis.io/docs/latest/commands/zrevrank/)
[^zadd]: [Redis – ZADD](https://redis.io/docs/latest/commands/zadd/)
[^debezium]: [Debezium – PostgreSQL connector](https://debezium.io/documentation/reference/stable/connectors/postgresql.html)
[^kafka]: [Apache Kafka – Introduction](https://kafka.apache.org/41/getting-started/introduction/)
[^hpa]: [Kubernetes – Horizontal Pod Autoscaling](https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale/)
[^sqsvis]: [Amazon SQS – Visibility timeout](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-visibility-timeout.html)
[^sqsdup]: [Amazon SQS – At-least-once delivery](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/standard-queues-at-least-once-delivery.html)
[^sqsdlq]: [Amazon SQS – Dead-letter queues](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-dead-letter-queues.html)
