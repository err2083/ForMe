# 배달 (Lv2, Summer/Winter Coding)

## 문제

<https://school.programmers.co.kr/learn/courses/30/lessons/12978>

- 마을 N개(1번부터)와 양방향 도로 `[a, b, 시간]`. 1번 마을에서 음식을 배달한다.
- 배달 시간이 **K 이하**인 마을의 개수를 구한다(1번 마을 포함).
- 1 ≤ N ≤ 50, 도로 ≤ 2,000, 시간 ≤ 10,000, K ≤ 500,000.
- **두 마을 사이에 도로가 여러 개 있을 수 있다.**

## 내 풀이 (2026-12-23, 12/21 문제, 정답)

- 걸린 시간: **70분** (20:50 시작). Lv2 상한 60분보다 10분 넘었다.
- 다익스트라는 처음이라 **템플릿을 보면서** 감을 익혔다. 그래서 70분은 풀이 시간보다 공부 시간에 가깝다.
- 시간을 쓴 곳: `road`를 `List<List<int[]>>` 인접리스트로 바꾸는 부분.

```java
import java.util.*;

class Solution {

    int n;
    List<List<int[]>> map;

    public int solution(int N, int[][] road, int K) {
        int answer = 0;
        n = N;

        map = new ArrayList<List<int[]>>();          // ← 타입을 다 적느라 시간이 걸림
        for (int i = 0; i <= n; i++) {
            map.add(new ArrayList<int[]>());
        }

        for (int i = 0; i < road.length; i++) {
            int[] data = road[i];
            int a = data[0];
            int b = data[1];
            int c = data[2];
            map.get(a).add(new int[]{b, c});
            map.get(b).add(new int[]{a, c});
        }

        int[] dist = distra(1);

        for (int i = 0; i < dist.length; i++) {      // ← 0번부터 셈. dist[0]이 MAX_VALUE라 우연히 맞음
            if (dist[i] <= K) answer++;
        }

        return answer;
    }

    private int[] distra(int start) {                // ← 이름 오타 (dijkstra)
        int[] dist = new int[n + 1];
        Arrays.fill(dist, Integer.MAX_VALUE);
        dist[start] = 0;

        // 노드, 거리
        PriorityQueue<int[]> pq = new PriorityQueue<int[]>(
            (a, b) -> Integer.compare(a[1], b[1])
        );

        pq.offer(new int[] {start, 0});
        while(!pq.isEmpty()) {
            int[] value = pq.poll();
            int node = value[0];
            int d = value[1];
            if (d > dist[node]) continue;

            for (int[] e : map.get(node)) {
                int nNode = e[0];
                int nd = d + e[1];

                if (nd < dist[nNode]) {
                    dist[nNode] = nd;
                    pq.offer(new int[]{nNode, nd});
                }
            }
        }

        return dist;
    }
}
```

## 해답 (모범 답안)

핵심: **1번에서 모든 마을까지의 최단 시간 = 시작점 하나인 다익스트라.** 그다음 `dist[i] <= K`인 마을을 센다.

- 간선 비용이 제각각(1 ~ 10,000)이라 BFS로는 안 되고 다익스트라를 쓴다.
- 시간: O(E log E) = 4,000 × 12 정도라 매우 빠르다.
- (틀: `JavaSyntax/05-stack-queue-deque-heap.md` 다익스트라 패턴, 개념: `Concepts/02-bfs-dfs.md` "비용이 제각각이면: 다익스트라")

```java
import java.util.*;

class Solution {
    public int solution(int N, int[][] road, int K) {
        // 1. 인접리스트 (외울 5줄)
        List<List<int[]>> graph = new ArrayList<>();
        for (int i = 0; i <= N; i++) graph.add(new ArrayList<>());
        for (int[] r : road) {
            graph.get(r[0]).add(new int[]{r[1], r[2]});
            graph.get(r[1]).add(new int[]{r[0], r[2]});   // 양방향
        }

        int[] dist = dijkstra(graph, N, 1);

        // 2. 1번부터 센다
        int answer = 0;
        for (int i = 1; i <= N; i++) if (dist[i] <= K) answer++;
        return answer;
    }

    int[] dijkstra(List<List<int[]>> graph, int n, int start) {
        int[] dist = new int[n + 1];
        Arrays.fill(dist, Integer.MAX_VALUE);
        dist[start] = 0;

        PriorityQueue<int[]> pq = new PriorityQueue<>((a, b) -> Integer.compare(a[1], b[1]));
        pq.offer(new int[]{start, 0});                    // {노드, 거리}

        while (!pq.isEmpty()) {
            int[] cur = pq.poll();
            int node = cur[0], d = cur[1];
            if (d > dist[node]) continue;                 // 이미 더 짧은 길로 처리됨

            for (int[] e : graph.get(node)) {
                int next = e[0], nd = d + e[1];
                if (nd < dist[next]) {                    // 더 짧아질 때만 갱신하고 넣는다
                    dist[next] = nd;
                    pq.offer(new int[]{next, nd});
                }
            }
        }
        return dist;
    }
}
```

### 다른 풀이: N ≤ 50이면 플로이드-워셜

50³ = 125,000번이라 3중 for문으로 충분하다. 외울 게 적어서 시험에서 빨리 쓸 수 있다.

```java
final int INF = 1_000_000_000;                // MAX_VALUE를 쓰면 더할 때 오버플로
int[][] d = new int[N + 1][N + 1];
for (int[] row : d) Arrays.fill(row, INF);
for (int i = 1; i <= N; i++) d[i][i] = 0;
for (int[] r : road) {
    d[r[0]][r[1]] = Math.min(d[r[0]][r[1]], r[2]);   // 같은 마을 사이 도로가 여러 개 → min
    d[r[1]][r[0]] = Math.min(d[r[1]][r[0]], r[2]);
}
for (int k = 1; k <= N; k++)                  // k(경유지)가 가장 바깥
    for (int i = 1; i <= N; i++)
        for (int j = 1; j <= N; j++)
            if (d[i][k] + d[k][j] < d[i][j]) d[i][j] = d[i][k] + d[k][j];
// 답: d[1][i] <= K 인 i 개수
```

- 예제 1 → `4`, 예제 2 → `4` (두 풀이 모두 확인).

## note (오답노트)

### 잘한 점

- **stale 체크 `if (d > dist[node]) continue;`**를 넣었다. 처음 쓸 때 가장 자주 빠뜨리는 줄이다.
  (없어도 답은 맞지만, 큐에 남은 오래된 값까지 처리해서 느려진다.)
- **dist가 줄어들 때만 `offer`** 한다. 리코쳇 로봇 때처럼 BFS와 섞지 않았다.
- 양방향 간선을 두 번 추가했다. 인접리스트라서 중복 도로도 따로 처리할 필요가 없다.
- `// 노드, 거리` 주석으로 `int[]` 인덱스 순서를 적어 뒀다.

### 1. 세는 루프는 노드 번호 범위로 → 0번부터 세서 우연히 맞음

```java
for (int i = 0; i < dist.length; i++)   // △ dist[0] = MAX_VALUE라서 우연히 안 세짐
for (int i = 1; i <= n; i++)            // O 의도대로
```

- 0번을 안 쓰는 배열에서 0번이 안 세진 건 **의도한 게 아니라 초기값 덕분**이다.
- 이모티콘 할인행사의 "100의 배수라서 우연히 맞음"과 같은 종류다. 조건이 바뀌면 바로 틀린다.

### 2. 인접리스트 변환에 시간을 씀 → 5줄을 외운다

```java
List<List<int[]>> graph = new ArrayList<>();
for (int i = 0; i <= n; i++) graph.add(new ArrayList<>());
for (int[] r : road) {
    graph.get(r[0]).add(new int[]{r[1], r[2]});
    graph.get(r[1]).add(new int[]{r[0], r[2]});   // 양방향일 때만
}
```

- `new ArrayList<>()`: 다이아몬드 `<>`로 타입을 반복해서 쓰지 않는다.
- 향상된 for문으로 `data`, `a`, `b`, `c` 같은 임시 변수를 없앤다.
- 쓰기 전에 두 가지만 확인한다.
  1. 노드 번호가 **0부터인지 1부터인지** → 리스트 크기를 `n` 또는 `n + 1`로 정한다.
  2. **단방향인지 양방향인지** → `add`를 한 줄 쓸지 두 줄 쓸지 정한다.
- 목표: **이 5줄을 1분 안에** 쓴다.

### 3. N이 작으면 인접행렬이나 플로이드도 된다 (중복 간선은 min)

- N ≤ 50 → `int[][]` 인접행렬이나 플로이드-워셜(N³)로도 된다.
- 단, 이 문제는 **같은 두 마을 사이에 도로가 여러 개** 있을 수 있다.
  행렬에 그냥 덮어쓰면 틀리니 `Math.min`으로 짧은 것만 남긴다. (이 문제의 함정)
- 플로이드의 INF는 `Integer.MAX_VALUE`가 아닌 `1_000_000_000`으로 둔다. 두 값을 더할 때 오버플로가 나기 때문이다.

### 4. 작은 것들

- `distra` → `dijkstra`. 이름 오타는 시험 중에 스스로를 헷갈리게 한다.
- `answer` 선언은 쓰는 곳(세는 루프 바로 위) 가까이에 둔다.
- 비교자는 `Integer.compare(a[1], b[1])`이 안전하다. 이 문제는 거리가 50만 이하라 `a[1] - b[1]`도 된다.

### 오늘 외울 것

1. 비용이 모두 같으면 **BFS**, 제각각(양수)이면 **다익스트라**, N이 작으면(≤ 100 정도) **플로이드**도 된다.
2. 다익스트라 핵심 두 줄: **꺼낼 때 `if (d > dist[node]) continue;`**, **넣을 때 `if (nd < dist[next])`이면 갱신하고 offer**.
3. 인접리스트 5줄: `new ArrayList<>()` + 향상된 for문. 0부터인지 1부터인지, 양방향인지 먼저 확인한다.
4. 세는 루프는 **노드 번호 범위(1 ~ N)**로 돈다. 초기값 덕분에 맞는 코드는 틀린 코드다.
5. 같은 두 점 사이 간선이 여러 개일 수 있으면 행렬에는 **min**을 넣는다.

### 다음 연습

- 템플릿 없이 배달을 다시 쓴다. 목표 **15분** (인접리스트 1~2분, 다익스트라 5~7분, 세기·검증 3분).
