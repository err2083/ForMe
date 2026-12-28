# 7. 안정 해시 (Consistent Hashing)

> **한 줄 요약**: 서버와 키를 같은 원(해시 링) 위에 올려서, **서버 수가 바뀌어도 일부 키만 옮기게** 하는 방법이다.

안정 해시는 "일관된 해싱", "컨시스턴트 해싱"이라고도 부릅니다. `➕ 보충` 표시는 강의 자료에 없어 원 논문, 공식 문서, 직접 돌린 계산으로 덧붙인 내용입니다.

## 한눈에 보기

| 단계 | 막힌 문제 | 해결 | 새로 생기는 고민 |
|:---:|---|---|---|
| 1 | 키를 어느 서버에 둘지 정해야 한다 | `hash(key) % N` | 서버 수가 바뀌면 키가 대부분 이동한다 |
| 2 | 서버 수(N)가 계산식에 들어 있다 | 해시 링 | 서버마다 맡는 구간의 크기가 다르다 |
| 3 | 구간이 고르지 않고, 죽은 서버의 몫이 한 곳에 몰린다 | 가상 노드 | 관리할 정보가 늘어난다 |
| 4 | 키 하나에 요청이 몰린다 | 안정 해시만으로는 못 푼다 | 키를 여러 서버에 두거나 캐시를 둔다 |

---

## 1단계. 나머지 연산으로 나누기

캐시 서버가 4대라면 키를 어디에 둘지 정하는 가장 쉬운 방법은 나머지 연산입니다.

```
서버 번호 = hash(key) % N      (N = 서버 수)
```

저장할 때와 읽을 때 같은 식을 쓰므로 키가 어디 있는지 따로 적어 둘 필요가 없습니다. 서버 수가 그대로라면 잘 동작합니다.

**문제**: 서버 한 대가 빠지면 N이 4에서 3으로 바뀌고, 거의 모든 키의 답이 달라집니다. 강의 예시에서 S1을 뺐을 때의 이동입니다.

![S1을 제거했을 때 S0와 S3의 키까지 이동하는 모습](images/07/01-mod-rehash.png)

| 키 | 원래 서버 | S1 제거 후 | 꼭 옮겨야 했나 |
|---|:---:|:---:|---|
| key0, key4 | S1 | S0, S2 | 예. 서버가 사라졌다 |
| key3 | S0 | S3 | **아니요.** S0는 멀쩡하다 |
| key5, key7 | S3 | S0 | **아니요.** S3도 멀쩡하다 |
| key1, key2, key6 | S0, S2 | 그대로 | – |

2개만 옮기면 되는데 5개가 움직였습니다. 이것을 **재해시(rehash) 문제**라고 합니다. 캐시라면 키를 엉뚱한 서버에서 찾게 되어 캐시 미스가 쏟아지고, 그 요청이 DB로 몰립니다. 저장소라면 데이터를 실제로 옮겨야 합니다.

> ➕ **보충**: 해시가 고르다면 서버를 N대에서 N+1대로 늘릴 때 나머지 방식은 약 N/(N+1)이 이동합니다. 3대 → 4대는 75%, 10대 → 11대는 약 91%입니다. **서버가 많을수록 더 나빠집니다.**

## 2단계. 해시 링

**해결**: 계산식에서 N을 없앱니다. 키뿐 아니라 **서버도 해시해서** 같은 원 위에 올립니다.

1. 해시 함수가 낼 수 있는 값을 한 줄로 늘어놓습니다. SHA-1이라면 0부터 2^160 − 1까지입니다.
2. 줄의 처음과 끝을 이어 원으로 만듭니다. 이것이 **해시 링**입니다.
3. 서버 이름이나 IP를 해시해 링 위에 서버를 놓습니다.
4. 키를 해시해 링 위의 위치를 찾고, **시계 방향으로 가장 먼저 만나는 서버**에 둡니다.

![서버 3대와 키 6개를 시계 방향으로 배치한 해시 링](images/07/02-hash-ring.png)

그리기 쉽게 원을 네모로 폈습니다. 화살표가 시계 방향이고, 키의 색은 담당 서버의 색입니다. 숫자는 링 한 바퀴를 1로 본 위치입니다(강의의 설명용 숫자).

- k1(0.15)과 k2(0.28)는 시계 방향으로 가다 S1(0.3)을 만납니다.
- k5(0.73)와 k6(0.87)은 끝까지 가도 서버가 없으므로, 0으로 돌아와 S0를 만납니다.

### 서버를 추가하면

S3를 0.8 위치에 넣습니다.

![S3를 추가하면 k5만 S3로 이동하는 링](images/07/03-add-server.png)

옮길 키는 **새 서버(S3)와 바로 앞 서버(S2) 사이**에 있는 것뿐입니다. k5만 S0에서 S3로 가고, k6은 S3를 이미 지난 위치라서 그대로 S0에 남습니다.

### 서버를 제거하면

이번에는 처음의 3대에서 S2를 뺍니다.

![S2를 제거하면 k3과 k4가 S0로 이동하는 링](images/07/04-remove-server.png)

S2가 맡던 k3, k4만 시계 방향의 다음 서버인 S0로 갑니다. 나머지 키는 그대로입니다.

**새 고민 두 가지**가 그림에 보입니다.

- **구간이 고르지 않습니다.** 서버 위치는 해시 값이라 간격이 제각각이고, 넓은 구간을 맡은 서버가 더 바쁩니다.
- **빠진 서버의 몫이 한 곳에 몰립니다.** S2가 빠지자 S0가 키 6개 중 4개를 맡게 됐습니다. S0도 버티지 못하면 장애가 이어질 수 있습니다.

## 3단계. 가상 노드 (Virtual Node, vnode)

**해결**: 서버 한 대를 링 위에 **여러 번** 올립니다. 가상 노드는 실제 서버를 가리키는 이름표일 뿐, 서버가 늘어나는 것은 아닙니다.

![서버 3대를 가상 노드 두 개씩으로 나눠 배치한 링](images/07/05-virtual-nodes.png)

여기서 S2가 빠지면 k2는 S1으로, k3은 S0로 갑니다. **빠진 서버의 몫을 여러 서버가 나눠 받습니다.** 반대로 서버를 추가하면 여러 서버에서 조금씩 받아 옵니다.

가상 노드의 위치도 해시나 무작위 값으로 정하는 것이 기본입니다. 강의 그림처럼 가지런히 섞이지는 않지만, **개수가 많아지면 불균형이 평균에 가까워집니다.**

> ➕ **보충: 얼마나 고르게 될까**
>
> 서버 10대에 키 10만 개를 SHA-1로 나눠 봤습니다. 서버 이름을 바꿔 가며 20번 돌린 평균이고, 1.00배가 완전히 고른 상태입니다. 실제 서비스의 측정값은 아닙니다.
>
> | 서버당 가상 노드 | 가장 바쁜 서버 | 가장 한가한 서버 | 한 대가 빠질 때 몫을 나눠 받는 서버 |
> |---:|---:|---:|---:|
> | 1 | 2.83배 | 0.08배 | 1대 |
> | 10 | 1.52배 | 0.58배 | 평균 6대 |
> | 100 | 1.17배 | 0.83배 | 9대 (남은 서버 전부) |
> | 1,000 | 1.05배 | 0.95배 | 9대 (남은 서버 전부) |

> ➕ **보충: 가상 노드의 또 다른 쓰임과 비용**
> - **성능이 다른 서버**: 좋은 서버에 가상 노드를 더 많이 주면 그만큼 더 맡습니다.[^dynamo]
> - **많을수록 좋은 것은 아닙니다.** 위치 정보가 늘고, 복제하는 저장소에서는 서로 얽히는 서버가 많아져 장애와 유지 보수 부담이 커집니다. Cassandra는 2.x에서 기본 256개였지만[^cass] 지금 설정 문서의 기본값은 16개입니다.[^cassyaml] 위치를 무작위로 뽑는 대신 계산해서 고르는 방식을 도입해 적은 수로도 균형을 맞춥니다.

## 4단계. 그래도 남는 문제: 인기 키

안정 해시가 고르게 나누는 것은 **키의 개수**입니다. 요청 수까지 고르게 해 주지는 않습니다. 유명인의 프로필처럼 키 하나에 요청이 몰리면, 가상 노드가 아무리 많아도 그 키는 결국 한 서버에 있습니다.

> ➕ **보충: 대응 방법**
> - **키를 여러 서버에 둡니다.** Akamai는 인기 있는 콘텐츠를 서버 k대에 나눠 맡깁니다.[^akamai]
> - **서버마다 상한을 둡니다.** 상한이 찬 서버는 건너뛰고 다음 서버로 보냅니다. Google이 발표한 "Consistent Hashing with Bounded Loads"입니다.[^bounded] 다만 **서로 다른 키가 몰린 경우**에 맞는 방법이라, 같은 키의 요청을 여러 서버가 받으려면 그 서버들 모두 데이터를 갖고 있거나 가져올 수 있어야 합니다.
> - 앞단에 캐시를 둡니다. ([1장 6단계](1_Scale_from_zero_to_millions_of_users.md))

---

## 비교와 헷갈리기 쉬운 점

### 나머지 방식과 안정 해시

| | `hash(key) % N` | 안정 해시 |
|---|---|---|
| N대에서 한 대 추가 | 약 N/(N+1) 이동 | 평균 약 1/(N+1) 이동 |
| 10대 → 11대 | 약 91% | 약 9% |
| 서버를 찾는 방법 | 나눗셈 한 번 | 정렬된 목록에서 이진 탐색 |
| 따로 가질 정보 | 서버 수와 순서 | 링 위의 가상 노드 목록 |
| 어울리는 곳 | 서버 수가 고정된 곳 | 서버가 늘고 주는 캐시, 분산 저장소 |

### 자주 하는 오해

| 오해 | 실제 |
|---|---|
| 키가 하나도 안 움직인다 | 움직인다. 다만 새 서버가 맡을 키나 빠진 서버의 키만 움직인다 |
| 안정 해시만 쓰면 부하가 고르다 | 기본 링은 고르지 않다. **고르게 만드는 것은 가상 노드**다. 강의는 '균등 분배'에 널리 쓰인다고 요약하지만, 원 논문이 정의한 핵심은 범위가 바뀔 때 **변화가 최소**라는 점이다[^karger] |
| 데이터도 알아서 옮겨진다 | 링은 **담당 서버만** 알려 준다. 캐시는 미스 후 다시 채우면 되지만, 저장소는 데이터를 직접 옮겨야 한다 |
| 서버가 죽어도 데이터는 안전하다 | 안정 해시는 복제가 아니다. 복제본이 따로 있어야 한다 |

> ➕ **보충: 링으로 복제본 위치도 정하기.** Dynamo는 시계 방향으로 계속 가면서 만나는 서버 N대에 복제본을 둡니다(여기서 N은 복제본 수). 이때 같은 실제 서버의 가상 노드를 또 만나면 **건너뜁니다.** 그러지 않으면 복제본 두 개가 한 서버에 놓일 수 있습니다.[^dynamo] 자세한 내용은 [8. 키-값 저장소](8_Design_key_value_store.md)에서 다룹니다.

> ➕ **보충: 해시 슬롯과는 다릅니다.** Redis Cluster는 안정 해시를 쓰지 않는다고 공식 문서에 적혀 있습니다. 키를 `CRC16(key) % 16384`로 고정된 슬롯에 넣고, 슬롯을 서버에 나눠 줍니다.[^redis] 나누는 수가 서버 수가 아니라 **항상 16384**라서 서버가 바뀌어도 키의 슬롯은 그대로이고, 일부 슬롯만 옮기면 됩니다.

## 코드로 보기

> ➕ **보충**: 링은 실제로는 **정렬된 배열**입니다. 시계 방향으로 첫 서버를 찾는 일은 이진 탐색이 됩니다.

```python
import bisect, hashlib

def h(s):
    return int.from_bytes(hashlib.sha1(s.encode()).digest(), "big")

class HashRing:
    def __init__(self, servers, vnodes=100):
        self.ring = sorted(
            (h(f"{s}#{i}"), s) for s in servers for i in range(vnodes)
        )
        self.points = [p for p, _ in self.ring]

    def get(self, key):
        i = bisect.bisect_left(self.points, h(key))
        return self.ring[i % len(self.ring)][1]   # 끝을 넘으면 처음으로

ring = HashRing(["S0", "S1", "S2"])
ring.get("user:42")   # 항상 같은 서버가 나온다
```

모든 클라이언트가 **같은 해시 함수와 같은 서버 목록**을 써야 같은 답을 얻습니다. 서버 목록이 서로 다르면 같은 키를 다른 서버에서 찾을 수 있습니다.

## 실제로 쓰는 곳

| 곳 | 쓰임 |
|---|---|
| Amazon Dynamo | 데이터를 여러 저장 서버에 나눈다. 가상 노드를 쓴다[^dynamo] |
| Apache Cassandra | 토큰 링으로 데이터를 서버에 나눈다[^cass] |
| Discord | 어떤 대상(예: 길드)이 어느 서버에 있는지 링으로 찾는다. 2017년 글 기준이다[^discord] |
| Akamai CDN | 한 클러스터 **안에서** 콘텐츠를 어느 서버가 맡을지 정한다[^akamai] |
| NGINX | `hash $request_uri consistent;`처럼 `consistent`를 붙이면 ketama 방식을 쓴다[^nginx] |

- **Dynamo와 DynamoDB는 다릅니다.** 강의가 말하는 것은 2007년 논문의 Dynamo입니다. 기존 노트는 DynamoDB라고 적었는데, DynamoDB 공식 문서에서 확인되는 것은 파티션 키를 내부 해시 함수에 넣어 파티션을 정한다는 것까지입니다.[^ddb]
- **NGINX의 기본값은 안정 해시가 아닙니다.** `consistent` 없이 `hash`만 쓰면 서버가 바뀔 때 대부분의 키가 다른 서버로 갈 수 있다고 문서가 알려 줍니다.[^nginx]

---

## 완성된 그림

키 하나가 서버를 찾아가는 전체 흐름입니다.

![키를 해시해 가상 노드와 실제 서버를 찾는 전체 흐름](images/07/06-overview.png)

점선은 복제본을 두는 저장소일 때만 해당합니다. 서버가 추가되거나 빠지면 2번의 가상 노드 목록만 바뀌고, 키의 해시 값은 바뀌지 않습니다.

## 복습 질문

먼저 답해 보고 펼쳐 보세요.

<details>
<summary>1. 캐시 서버 10대에 `% N` 방식을 쓰다가 한 대를 늘리면 무슨 일이 생길까?</summary>

약 91%의 키가 다른 서버로 계산됩니다. 데이터는 원래 서버에 있는데 엉뚱한 서버에서 찾으므로 캐시 미스가 한꺼번에 나고, 그 요청이 DB로 몰립니다. 안정 해시라면 평균 약 9%만 영향을 받습니다.
</details>

<details>
<summary>2. 링에 S0(0), S1(0.3), S2(0.6)가 있다. S3를 0.45에 넣으면 어떤 키가 어디서 어디로 옮겨질까?</summary>

S1(0.3)과 S3(0.45) 사이의 키가 S2에서 S3로 옮겨집니다. 그 키들은 원래 시계 방향으로 가서 S2를 만났기 때문입니다. 그림의 키 중에서는 k3(0.4)만 해당합니다.
</details>

<details>
<summary>3. 가상 노드가 푸는 문제 두 가지는?</summary>

첫째, 서버마다 맡는 구간의 크기가 달라 생기는 불균형을 줄입니다. 둘째, 서버가 빠졌을 때 그 몫이 다음 서버 한 대에 몰리지 않고 여러 서버로 나뉩니다. 서버 성능에 맞춰 개수를 다르게 줄 수도 있습니다.
</details>

<details>
<summary>4. 가상 노드를 충분히 뒀는데 한 서버만 바쁘다. 왜 그럴까?</summary>

특정 키에 요청이 몰렸을 수 있습니다. 가상 노드는 키의 개수를 고르게 할 뿐, 한 키의 요청을 나누지는 못합니다. 그 키를 여러 서버에 두거나 앞단에 캐시를 둡니다.
</details>

<details>
<summary>5. 가상 노드를 쓰면서 복제본을 3개 둘 때 조심할 점은?</summary>

시계 방향으로 만나는 가상 노드 3개가 같은 실제 서버의 것일 수 있습니다. 이미 고른 실제 서버는 건너뛰고 서로 다른 3대를 골라야 합니다.
</details>

## 참고 자료

강의 자료 「Design Consistent Hashing」을 바탕으로 했고, 아래 문서로 내용을 확인했습니다. (확인일: 2026-12-28)

[^karger]: [Karger 외 – Consistent Hashing and Random Trees (1997)](https://www.cs.princeton.edu/courses/archive/fall09/cos518/papers/chash.pdf)
[^dynamo]: [Amazon – Dynamo: Amazon's Highly Available Key-value Store (2007)](https://www.allthingsdistributed.com/files/amazon-dynamo-sosp2007.pdf)
[^cass]: [Apache Cassandra – Dynamo](https://cassandra.apache.org/doc/latest/cassandra/architecture/dynamo.html)
[^cassyaml]: [Apache Cassandra – cassandra.yaml](https://cassandra.apache.org/doc/latest/cassandra/managing/configuration/cass_yaml_file.html)
[^discord]: [Discord – How Discord Scaled Elixir to 5,000,000 Concurrent Users (2017)](https://discord.com/blog/how-discord-scaled-elixir-to-5-000-000-concurrent-users)
[^akamai]: [Maggs, Sitaraman – Algorithmic Nuggets in Content Delivery (2015)](https://people.cs.umass.edu/~ramesh/Site/PUBLICATIONS_files/CCRpaper_1.pdf)
[^bounded]: [Google Research – Consistent Hashing with Bounded Loads](https://research.google/blog/consistent-hashing-with-bounded-loads/)
[^nginx]: [NGINX – ngx_http_upstream_module, hash](https://nginx.org/en/docs/http/ngx_http_upstream_module.html#hash)
[^redis]: [Redis – Scale with Redis Cluster](https://redis.io/docs/latest/operate/oss_and_stack/management/scaling/)
[^ddb]: [Amazon DynamoDB – Partitions and data distribution](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/HowItWorks.Partitions.html)
