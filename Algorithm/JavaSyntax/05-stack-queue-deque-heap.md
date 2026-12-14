# 05. Stack / Queue / Deque / Heap

## 결론부터

| 용도 | 쓸 것 |
|---|---|
| 스택 | `Deque<Integer> st = new ArrayDeque<>();` |
| 큐 | `Queue<Integer> q = new ArrayDeque<>();` |
| 덱 | `Deque<Integer> dq = new ArrayDeque<>();` |
| 최소 힙 | `new PriorityQueue<>()` |
| 최대 힙 | `new PriorityQueue<>(Collections.reverseOrder())` |

### 왜 Stack / LinkedList 를 안 쓰나

- `Stack` : Vector 기반, 동기화 때문에 느림. 레거시.
- `LinkedList` : 노드 객체 생성 → 느리고 메모리 많이 씀.
- `ArrayDeque` : 둘 다 대체 가능, 가장 빠름.
- 단, `ArrayDeque` 는 **null 저장 불가**.

## 스택 (ArrayDeque)

```java
Deque<Integer> st = new ArrayDeque<>();
st.push(1);        // 위에 넣기
st.push(2);
st.peek();         // 2 (보기만)
st.pop();          // 2 (꺼내기)
st.isEmpty();
st.size();
```

- 빈 스택에서 `pop()` → 예외 (NoSuchElementException).
- 빈 스택에서 `peek()` → **null**.
- 항상 `!st.isEmpty()` 먼저 확인.

```java
// 괄호 검사
boolean valid(String s) {
    Deque<Character> st = new ArrayDeque<>();
    for (char c : s.toCharArray()) {
        if (c == '(') st.push(c);
        else {
            if (st.isEmpty()) return false;
            st.pop();
        }
    }
    return st.isEmpty();
}
```

> 스택을 for-each 로 돌면 **top 부터** 나온다.

## 큐 (ArrayDeque)

```java
Queue<Integer> q = new ArrayDeque<>();
q.offer(1);        // 뒤에 넣기
q.offer(2);
q.peek();          // 1 (보기만, 비면 null)
q.poll();          // 1 (꺼내기, 비면 null)
q.isEmpty();
q.size();
```

| 동작 | 예외 던짐 | null/false 반환 |
|---|---|---|
| 넣기 | `add` | `offer` |
| 꺼내기 | `remove` | `poll` |
| 보기 | `element` | `peek` |

### BFS 기본 틀

```java
int bfs(int[][] map, int sx, int sy) {
    int n = map.length, m = map[0].length;
    int[] dx = {-1, 1, 0, 0};
    int[] dy = {0, 0, -1, 1};
    int[][] dist = new int[n][m];
    for (int[] row : dist) Arrays.fill(row, -1);

    Queue<int[]> q = new ArrayDeque<>();
    q.offer(new int[]{sx, sy});
    dist[sx][sy] = 0;          // 넣을 때 방문 처리

    while (!q.isEmpty()) {
        int[] cur = q.poll();
        int x = cur[0], y = cur[1];
        for (int d = 0; d < 4; d++) {
            int nx = x + dx[d], ny = y + dy[d];
            if (nx < 0 || ny < 0
                    || nx >= n || ny >= m) continue;
            if (map[nx][ny] == 0) continue; // 벽
            if (dist[nx][ny] != -1) continue;
            dist[nx][ny] = dist[x][y] + 1;
            q.offer(new int[]{nx, ny});
        }
    }
    return dist[n - 1][m - 1];
}
```

### 레벨 단위 BFS

```java
int level = 0;
while (!q.isEmpty()) {
    int size = q.size();       // 미리 저장!
    for (int i = 0; i < size; i++) {
        int cur = q.poll();
        // ...
    }
    level++;
}
```

## 덱 (양쪽 끝)

```java
Deque<Integer> dq = new ArrayDeque<>();
dq.offerFirst(1);   // 앞에 넣기
dq.offerLast(2);    // 뒤에 넣기  [1, 2]
dq.peekFirst();     // 1
dq.peekLast();      // 2
dq.pollFirst();     // 1 꺼내기
dq.pollLast();      // 2 꺼내기
```

| | 앞 (First) | 뒤 (Last) |
|---|---|---|
| 넣기 | `offerFirst` / `addFirst` | `offerLast` / `addLast` |
| 꺼내기 | `pollFirst` / `removeFirst` | `pollLast` / `removeLast` |
| 보기 | `peekFirst` / `getFirst` | `peekLast` / `getLast` |

- 스택 `push/pop/peek` = `First` 쪽.
- 큐 `offer/poll/peek` = 뒤에 넣고 앞에서 꺼냄.
- 0-1 BFS: 비용 0 → `offerFirst`, 비용 1 → `offerLast`.

## PriorityQueue (힙)

```java
// 최소 힙 (기본)
PriorityQueue<Integer> minPq = new PriorityQueue<>();

// 최대 힙
PriorityQueue<Integer> maxPq =
        new PriorityQueue<>(Collections.reverseOrder());
// 또는
PriorityQueue<Integer> maxPq2 =
        new PriorityQueue<>((a, b) -> b - a);

minPq.offer(3);
minPq.offer(1);
minPq.peek();   // 1
minPq.poll();   // 1
minPq.size();
```

> PQ 를 for-each / toString 하면 **정렬 순서 아님**.
> 순서대로 보려면 poll 로 꺼내야 함.

### int[] 원소

```java
// [0] 기준 오름차순
PriorityQueue<int[]> pq =
        new PriorityQueue<>((a, b) -> a[0] - b[0]);

// [1] 오름차순, 같으면 [0] 내림차순
PriorityQueue<int[]> pq2 = new PriorityQueue<>(
        (a, b) -> a[1] != b[1]
                ? Integer.compare(a[1], b[1])
                : Integer.compare(b[0], a[0]));

pq.offer(new int[]{5, 2});
int[] top = pq.poll();
```

> 값이 클 수 있으면 `a[0] - b[0]` 대신
> `Integer.compare(a[0], b[0])` (오버플로 방지).

### long 비용이면

```java
PriorityQueue<long[]> pq =
        new PriorityQueue<>(
                (a, b) -> Long.compare(a[0], b[0]));
```

### 커스텀 클래스

```java
class Node implements Comparable<Node> {
    int to, cost;
    Node(int to, int cost) {
        this.to = to;
        this.cost = cost;
    }
    @Override
    public int compareTo(Node o) {
        return Integer.compare(this.cost, o.cost);
    }
}

PriorityQueue<Node> pq = new PriorityQueue<>();
pq.offer(new Node(1, 10));
```

- Solution 안에 둘 땐 `static class Node` 또는
  Solution 밖에 `class Node` 로 선언.
- Comparable 없으면 생성자에 Comparator 전달:
  `new PriorityQueue<>((a, b) -> a.cost - b.cost)`

## 다익스트라 패턴

```java
int[] dijkstra(List<List<int[]>> g, int start) {
    int n = g.size();
    int[] dist = new int[n];
    Arrays.fill(dist, Integer.MAX_VALUE);
    dist[start] = 0;

    // {노드, 거리}
    PriorityQueue<int[]> pq = new PriorityQueue<>(
            (a, b) -> Integer.compare(a[1], b[1]));
    pq.offer(new int[]{start, 0});

    while (!pq.isEmpty()) {
        int[] cur = pq.poll();
        int u = cur[0], d = cur[1];
        if (d > dist[u]) continue; // 낡은 값

        for (int[] e : g.get(u)) {   // e = {to, w}
            int v = e[0];
            int nd = d + e[1];
            if (nd < dist[v]) {
                dist[v] = nd;
                pq.offer(new int[]{v, nd});
            }
        }
    }
    return dist;
}
```

핵심 포인트:
- PQ 에 **(노드, 그 시점 거리)** 를 같이 넣는다.
- 꺼냈을 때 `d > dist[u]` 면 버린다 (decrease-key 대신).
- 거리 합이 int 넘을 수 있으면 `long[]` 로.
- `dist` 초기값 MAX_VALUE 에 더하지 않도록 주의
  (위 코드는 꺼낸 d 가 유한값이라 안전).
