# 4. 자료구조로 만드는 서비스 (Data Structure Service)

> **한 줄 요약**: 큰 시스템의 부품도 속을 보면 기본 자료구조다. **"어떤 동작이 빨라야 하는가"** 로 자료구조를 고른다.

예를 들어 Redis는 해시 테이블로 키를 찾고,[^redisdict] 메시지 큐는 큐, DB 인덱스는 트리를 바탕으로 합니다. 자료구조 이름을 외우기보다 **"이 기능은 무엇을 빨리 해야 하나"** 를 따라가면 됩니다. `➕ 보충` 표시는 강의 자료에 없어 공식 문서 등으로 덧붙인 내용입니다.

## 한눈에 보기

| 이런 기능이 필요하면 | 자료구조 | 서비스 예 | 핵심 동작의 속도 |
|---|---|---|---|
| 순서대로 보관하고 번호로 꺼내기 | 배열 | 할 일 목록 | 번호로 읽기 O(1) |
| 중간에 끼우고 빼기 | 연결 리스트 | 할 일 목록 | 위치를 알 때 O(1) |
| 가장 최근 것부터 | 스택 | 되돌리기 (Undo) | O(1) |
| 먼저 온 것부터 | 큐 | 고객 상담 대기 | O(1) |
| 이름으로 바로 찾기 | 해시 테이블 | 캐시 | 평균 O(1) |
| 앞 글자로 찾기 | 트라이 | 검색어 자동 완성 | 앞 글자 위치까지 입력 길이만큼 |
| 급한 것부터 | 우선순위 큐 | 작업 스케줄러 | 넣고 빼기 O(log n) |
| 정렬 유지, 범위 찾기 | 균형 트리 | DB 인덱스 | O(log n) |
| 서로의 관계 | 그래프 | SNS 친구, 팔로우 | 한 사람의 이웃을 읽는 데 이웃 수만큼 |

> **O(1)과 O(log n)**: 데이터가 100만 개일 때 O(1)은 개수와 상관없이 일정하고, O(log n)은 약 20번, O(n)은 최대 100만 번 확인하는 정도입니다.

---

## 1. 할 일 목록: 배열과 연결 리스트

**문제**: 할 일을 순서대로 보관하고, 추가하고 지워야 합니다.
**해결**: 붙어 있는 칸에 차례로 넣거나(배열), 흩어진 칸을 서로 연결합니다(연결 리스트).

![배열은 주소가 100, 101, 102로 이어지고 연결 리스트는 다음 주소를 따라 100, 250, 170으로 이동한다](images/04/01-array-vs-list.png)

배열은 주소가 이어져 있어 "세 번째는 102번지"라고 바로 계산할 수 있습니다. 연결 리스트는 흩어져 있어 앞에서부터 따라가야 합니다. (번지는 설명용 숫자)

| | 배열 | 연결 리스트 |
|---|---|---|
| 비유 | 번호가 붙은 사물함 | 다음 장소가 적힌 보물찾기 쪽지 |
| n번째 읽기 | O(1), 바로 계산 | O(n), 처음부터 따라감 |
| 중간에 추가, 삭제 | O(n), 뒤를 모두 밀어야 함 | O(1), 단 **그 위치를 이미 알 때** |
| 메모리 | 연속으로 붙어 있음 | 칸마다 다음 주소를 함께 저장 |

강의의 기준은 **개수가 정해져 있으면 배열, 계속 바뀌면 연결 리스트**입니다. 크기가 고정된 기본 배열을 기준으로 한 구분입니다.

> ➕ **보충: 실무에서는 대부분 동적 배열을 씁니다.** Java의 `ArrayList`는 배열이지만 자리가 부족하면 스스로 커집니다. 맨 뒤에 추가하는 비용은 여러 번을 평균 내면 O(1)이고, 공식 문서는 `LinkedList`보다 상수 비용(한 번 처리할 때 드는 기본 비용)이 낮다고 설명합니다.[^arraylist] "목록이 바뀐다"는 이유만으로 `LinkedList`를 고를 필요는 없습니다.

## 2. 되돌리기(Undo): 스택

**문제**: Ctrl+Z를 누르면 **가장 마지막에 한 일**부터 취소해야 합니다.
**해결**: 나중에 넣은 것이 먼저 나오는 스택(LIFO, Last In First Out)을 씁니다. 쌓아 둔 접시를 위에서부터 꺼내는 것과 같습니다.

![새 작업을 맨 위에 쌓고 Ctrl+Z는 맨 위부터 꺼내는 스택](images/04/02-stack.png)

> ➕ **보충**
> - 다시 실행(Redo)은 스택을 하나 더 두면 됩니다. 취소한 작업을 Redo 스택에 옮겼다가 다시 꺼냅니다. 취소한 뒤 새 작업을 하면 보통 Redo 스택은 비웁니다.
> - 기록을 끝없이 쌓으면 메모리를 계속 쓰므로, 보통 개수를 제한하고 가장 오래된 것부터 버립니다.
> - Java에서는 `Stack` 대신 `ArrayDeque`를 씁니다. 공식 문서에 스택으로 쓸 때 `Stack`보다, 큐로 쓸 때 `LinkedList`보다 빠를 가능성이 높다고 되어 있습니다.[^arraydeque]

## 3. 고객 상담 대기: 큐

**문제**: 상담 요청은 **온 순서대로** 처리해야 공평합니다.
**해결**: 먼저 넣은 것이 먼저 나오는 큐(FIFO, First In First Out)를 씁니다.

![새 고객은 맨 뒤에 추가되고 상담원은 맨 앞 고객부터 받는 큐](images/04/03-queue.png)

콜센터와 온라인 상담뿐 아니라, [1장](1_Scale_from_zero_to_millions_of_users.md)에서 본 **메시지 큐**의 기본 생각도 같습니다. 다만 메시지 큐는 여러 서버에 걸쳐 동작하므로 순서가 항상 지켜지지는 않습니다. 예를 들어 Amazon SQS 표준 큐는 메시지가 가끔 순서와 다르게 올 수 있습니다.[^sqs]

## 4. 캐시: 해시 테이블

**문제**: 같은 데이터를 매번 DB에서 찾으면 느립니다.
**해결**: 한 번 읽은 값을 메모리의 해시 테이블에 둡니다. 키를 해시 함수에 넣으면 **저장 위치(버킷)를 바로 계산**할 수 있어 처음부터 뒤질 필요가 없습니다.

![키를 해시 함수에 넣어 버킷 번호를 얻고 바로 그 칸으로 가는 그림](images/04/04-hash-table.png)

| 고민 | 설명 |
|---|---|
| 충돌 | 서로 다른 키가 같은 칸에 들어갈 수 있다. 한 칸에 몰리면 느려지므로 O(1)은 키가 **고르게 퍼진다는 전제**가 있다[^hashmap] |
| 순서 없음 | "10부터 20까지" 같은 범위 찾기나 정렬에는 맞지 않는다 |
| 메모리 한계 | 계속 쌓을 수 없으니 일부를 버려야 한다 |

> ➕ **보충: 최근에 쓴 것만 남기는 LRU 캐시.** 강의가 말하는 "최근에 접근한 항목"을 관리하려면 해시 테이블만으로는 부족합니다. **해시 테이블(빨리 찾기) + 이중 연결 리스트(사용 순서)** 를 함께 써서, 쓰인 항목을 한쪽 끝으로 옮기고 반대쪽 끝을 버립니다. Java의 `LinkedHashMap`은 접근 순서 모드를 제공해 LRU 캐시에 알맞습니다.[^lhm] Redis는 메모리를 아끼려고 정확한 LRU 대신 몇 개를 뽑아 비교하는 근사 방식을 씁니다.[^redis]

## 5. 검색어 자동 완성: 트라이

**문제**: `ca`까지 입력하면 `car`, `card`, `cat`을 보여 줘야 합니다. 전체 단어를 매번 훑으면 느립니다.
**해결**: 앞 글자를 공유하는 단어를 한 가지로 묶은 트리, 트라이(Trie)를 씁니다.

검색창뿐 아니라 주소 같은 **폼 입력칸**의 자동 완성에도 쓰입니다.

![c, a를 따라가면 car, card, cat이 나오는 트라이](images/04/05-trie.png)

`c → a`까지 내려가면 그 아래에 있는 단어가 모두 후보입니다. ✅는 단어가 끝나는 지점입니다.

| | 트라이 | 해시 테이블 |
|---|---|---|
| 방법 | 글자를 따라 내려간다 | `"ca" → [car, cat, card]`처럼 앞 글자별 결과를 미리 저장 |
| 장점 | 앞 글자를 공유해 저장 | 한 번에 결과를 얻는다 |
| 대가 | 아래쪽 단어를 모아야 한다 | 앞 글자마다 목록을 저장하고 갱신해야 한다 |

일반 해시 테이블에 단어만 넣으면 `ca`로 시작하는 단어를 찾을 수 없습니다. 두 방식을 섞어, 트라이의 각 지점에 인기 검색어를 미리 저장해 둘 수도 있습니다. 자세한 설계는 [17. 검색어 자동 완성](17_Design_a_search_autocomplete_system.md)에서 다룹니다.

> ➕ **보충**: Elasticsearch의 completion suggester는 빠른 조회용 자료구조를 메모리에 둡니다.[^es] 개발사 블로그는 이것을 FST라고 부르며, 트라이처럼 앞 글자부터 길을 따라가 후보를 찾는 그래프로 설명합니다.[^fst]

## 6. 작업 스케줄러: 우선순위 큐

**문제**: 통계 집계가 먼저 들어왔다고 장애 복구를 기다리게 할 수는 없습니다.
**해결**: 들어온 순서가 아니라 **우선순위가 높은 것부터** 꺼냅니다. 응급실과 같습니다.

![들어온 순서와 상관없이 우선순위 9, 5, 1 순으로 나오는 그림](images/04/06-priority-queue.png)

보통 **힙(heap)** 으로 만듭니다. Java의 `PriorityQueue`는 넣고 빼는 데 O(log n), 맨 앞을 보는 데 O(1)입니다.[^pq]

운영체제의 프로세스 스케줄링이나, 작업에 우선순위가 필요한 프로그램에 쓰입니다. 예를 들어 Apache Airflow는 작업마다 `priority_weight`를 주어 실행 대기열에서의 우선순위를 정합니다.[^airflow]

> ➕ **보충: 주의할 점**
> - 강의는 우선순위가 높은 작업이 먼저 **완료**된다고 하지만, 우선순위 큐가 정하는 것은 **꺼내는(시작하는) 순서**입니다. 여러 작업이 함께 돌면 짧은 작업이 먼저 끝날 수 있습니다.
> - 급한 일이 계속 들어오면 낮은 우선순위는 영영 실행되지 않을 수 있습니다(**기아 현상**). 기다린 작업의 우선순위를 올려 주는 방법으로 막습니다.[^ostep]
> - `PriorityQueue`는 우선순위가 같을 때의 순서를 보장하지 않습니다.[^pq] 먼저 온 순서가 필요하면 들어온 번호도 비교해야 합니다.

## 7. DB 인덱스: 이진 탐색 트리에서 B-tree까지

**문제**: 인덱스가 없으면 100만 행 중 하나를 찾으려고 전체를 읽을 수 있습니다.
**해결**: 데이터를 **정렬된 트리**로 관리합니다. 한 번 비교할 때마다 찾을 범위가 줄어듭니다.

![50을 기준으로 작으면 왼쪽, 크면 오른쪽으로 내려가는 이진 탐색 트리](images/04/07-bst.png)

이진 탐색 트리(BST)에서 60을 찾는 과정은 `50보다 크다 → 70보다 작다 → 60`, 세 번입니다. 균형이 잡혀 있으면 찾기, 넣기, 지우기가 모두 O(log n)입니다. 하지만 1, 2, 3, 4…처럼 정렬된 순서로 넣으면 한 줄로 길어져 **O(n)** 까지 느려집니다. 그래서 스스로 균형을 맞추는 트리가 필요합니다.

### ➕ 보충: 실제 DB는 B-tree 계열을 많이 씁니다

강의는 DB 인덱스의 예로 BST를 들지만, MySQL의 InnoDB 인덱스는 공간 인덱스를 빼면 **B-tree** 자료구조입니다.[^innodb]

![한 노드에 값이 여러 개 있고 구간별로 나뉘어 내려가는 B-tree](images/04/08-btree.png)

왼쪽이 맨 위 노드입니다. 40을 찾는다면 `30 이상 60 미만` 길을 골라 두 번 만에 찾습니다. 30과 60이 두 번 나오는 것은 맨 위 노드가 길 안내만 하고, 실제 항목은 맨 끝(리프) 노드에 두기 때문입니다.

| | 이진 탐색 트리 | B-tree 계열 |
|---|---|---|
| 노드 하나의 값 | 1개 | 한 페이지에 들어가는 만큼 여러 개 |
| 100만 개일 때 높이 | 균형이 잡혀도 약 20층 | 한 노드에서 100갈래로 나뉘면 3층 (100 × 100 × 100) |
| 잘 맞는 곳 | 메모리 | 디스크 |

100갈래는 계산하기 쉽게 고른 숫자이고, 실제로는 키 크기에 따라 달라집니다. 디스크는 메모리보다 훨씬 느립니다. InnoDB는 기본 16KB 페이지 단위로 저장하므로,[^innodb] 한 페이지에 값을 많이 담아 **높이를 낮추면 디스크를 읽는 횟수가 줄어듭니다.**

**해시와 트리, 무엇을 고를까?** `id = 42`처럼 정확히 일치하는 것만 찾으면 해시도 좋습니다. `age > 20`이나 `BETWEEN` 같은 범위 검색은 정렬된 B-tree가 할 수 있고 해시 인덱스는 할 수 없습니다.[^btreehash]

> 강의는 조회와 수정이 잦은 DB에 효과적이라고 합니다. 다만 데이터를 바꿀 때 인덱스도 함께 고쳐야 하므로, **인덱스가 많을수록 쓰기 부담이 커집니다.**[^pgindex]

## 8. SNS 관계: 그래프

**문제**: 누가 누구와 연결됐는지, 친구의 친구는 누구인지 알아야 합니다.
**해결**: 사용자를 **정점(vertex)**, 관계를 **간선(edge)** 으로 표현합니다.

![팔로우는 화살표가 있는 방향 그래프, 친구는 화살표가 없는 무방향 그래프](images/04/09-graph.png)

| | 방향 그래프 | 무방향 그래프 |
|---|---|---|
| 뜻 | A → B 이지만 B → A는 아닐 수 있다 | 연결되면 양쪽 모두 |
| 예 | 인스타그램 팔로우 | 페이스북 친구 |

> ➕ **보충**: 저장할 때는 사용자마다 이웃 목록을 두는 **인접 리스트**가 흔합니다. 사용자가 수억 명이어도 한 사람의 친구는 그중 극히 일부라서, 모든 쌍을 표로 만들면 거의 다 빈칸이 되기 때문입니다.
>
> **꼭 그래프 DB가 필요한 것은 아닙니다.** "내 팔로워 목록"처럼 한 단계만 보면 관계형 DB의 `follows(follower_id, followee_id)` 테이블로 충분합니다. 친구의 친구의 친구처럼 여러 단계를 자주 따라가면 관계형 DB는 그만큼 조인을 거듭해야 하므로,[^neo4j] Neo4j 같은 그래프 DB를 고려합니다.

---

## 어떤 자료구조를 고를까

1. **무엇으로 찾나?** 번호 → 배열, 정확한 키 → 해시 테이블, 앞 글자 → 트라이, 범위 → 균형 트리
2. **어떤 순서로 꺼내나?** 최근 것 → 스택, 먼저 온 것 → 큐, 급한 것 → 우선순위 큐
3. **관계가 핵심인가?** 그래프

기능 하나에 **여러 개를 섞기도** 합니다. LRU 캐시는 해시 테이블과 연결 리스트를 함께 씁니다.

---

## 완성된 그림

SNS 하나를 만든다고 하면, 이 장의 자료구조가 이렇게 한자리에 모입니다. 이해를 돕기 위한 예시이며, 기능마다 정답이 하나인 것은 아닙니다.

![SNS의 기능마다 어울리는 자료구조를 연결한 그림](images/04/10-overview.png)

## 복습 질문

먼저 답해 보고 펼쳐 보세요.

<details>
<summary>1. 목록이 자주 바뀌면 항상 연결 리스트가 좋을까?</summary>

아닙니다. 끼울 위치를 이미 알 때만 O(1)이고, 위치를 찾는 데 O(n)이 걸립니다. 맨 뒤에 추가하는 일이 대부분이면 `ArrayList` 같은 동적 배열이 보통 더 낫습니다.
</details>

<details>
<summary>2. LRU 캐시를 해시 테이블만으로 만들기 어려운 이유는?</summary>

해시 테이블은 무엇이 가장 오래전에 쓰였는지 모릅니다. 찾으려면 전체를 훑어야 합니다. 이중 연결 리스트로 사용 순서를 함께 관리하면 찾기, 순서 바꾸기, 버리기가 모두 평균 O(1)입니다.
</details>

<details>
<summary>3. DB가 이진 탐색 트리 대신 B-tree 계열을 쓰는 이유는?</summary>

노드 하나에 값을 많이 담아 트리 높이가 낮아지고, 그만큼 디스크를 읽는 횟수가 줄기 때문입니다. 스스로 균형을 맞추므로 정렬된 순서로 넣어도 한 줄로 길어지지 않습니다.
</details>

<details>
<summary>4. "생성일이 최근 7일인 주문"을 찾을 때 해시 인덱스가 맞지 않는 이유는?</summary>

해시는 값을 흩어 놓아 순서가 남지 않으므로 범위를 이어서 읽을 수 없습니다. 정렬된 B-tree 인덱스는 시작 지점을 찾은 뒤 차례로 읽으면 됩니다.
</details>

<details>
<summary>5. 우선순위 큐만 쓰는 작업 스케줄러에서 생길 수 있는 문제는?</summary>

급한 작업이 계속 들어오면 낮은 우선순위 작업이 끝없이 밀립니다. 기다린 시간에 따라 우선순위를 올리거나, 낮은 우선순위 작업의 처리 몫을 따로 떼어 둡니다.
</details>

## 참고 자료

강의 자료 「Data Structure Service」를 바탕으로 했고, 아래 문서로 내용을 확인했습니다. (확인일: 2026-12-28)

[^redisdict]: [Redis 7.4 소스 – dict.c (Hash Tables Implementation)](https://github.com/redis/redis/blob/7.4/src/dict.c)
[^arraylist]: [Java 21 – ArrayList](https://docs.oracle.com/en/java/javase/21/docs/api/java.base/java/util/ArrayList.html)
[^arraydeque]: [Java 21 – ArrayDeque](https://docs.oracle.com/en/java/javase/21/docs/api/java.base/java/util/ArrayDeque.html)
[^sqs]: [Amazon SQS – Standard queues](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/standard-queues.html)
[^hashmap]: [Java 21 – HashMap](https://docs.oracle.com/en/java/javase/21/docs/api/java.base/java/util/HashMap.html)
[^lhm]: [Java 21 – LinkedHashMap](https://docs.oracle.com/en/java/javase/21/docs/api/java.base/java/util/LinkedHashMap.html)
[^redis]: [Redis – Key eviction](https://redis.io/docs/latest/develop/reference/eviction/)
[^es]: [Elasticsearch 8.19 – Suggesters](https://www.elastic.co/guide/en/elasticsearch/reference/8.19/search-suggesters.html)
[^fst]: [Elastic Blog – You Complete Me](https://www.elastic.co/blog/you-complete-me)
[^pq]: [Java 21 – PriorityQueue](https://docs.oracle.com/en/java/javase/21/docs/api/java.base/java/util/PriorityQueue.html)
[^airflow]: [Apache Airflow – Priority Weights](https://airflow.apache.org/docs/apache-airflow/stable/administration-and-deployment/priority-weight.html)
[^ostep]: [Operating Systems: Three Easy Pieces – Multi-Level Feedback Queue](https://pages.cs.wisc.edu/~remzi/OSTEP/cpu-sched-mlfq.pdf) (8.3 The Priority Boost)
[^innodb]: [MySQL 8.4 – The Physical Structure of an InnoDB Index](https://dev.mysql.com/doc/refman/8.4/en/innodb-physical-structure.html)
[^btreehash]: [MySQL 8.4 – Comparison of B-Tree and Hash Indexes](https://dev.mysql.com/doc/refman/8.4/en/index-btree-hash.html)
[^pgindex]: [PostgreSQL – Indexes: Introduction](https://www.postgresql.org/docs/current/indexes-intro.html)
[^neo4j]: [Neo4j – Graph database vs. relational database](https://neo4j.com/docs/getting-started/appendix/graphdb-concepts/graphdb-vs-rdbms/) (그래프 DB 회사의 설명)
