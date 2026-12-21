# 경주로 건설 (Lv3, 2020 카카오 인턴십)

## 문제

<https://school.programmers.co.kr/learn/courses/30/lessons/67259>

- N × N 격자. 0은 빈칸, 1은 벽. (0, 0)에서 (N-1, N-1)까지 도로를 깐다.
- 직선 도로 한 칸은 **100원**, 방향이 꺾이면 코너 **500원**이 추가된다 (꺾는 칸은 100 + 500 = 600).
- 최소 건설 비용을 구한다. 3 ≤ N ≤ 25.

## 내 풀이 (2026-12-20 ~ 21, 정답)

- 걸린 시간: **어제 90분 (실패) + 오늘 40분 = 총 130분**.
- 어제 시간을 다 쓴 곳: **상태 정의**.
  칸마다 최소 비용 하나만 두고 "더 싸게 도착하면 갱신"했다.
  → **지금은 더 비싸게 도착했어도 방향 때문에 나중에 더 싸질 수 있다**는 걸 놓쳤다.
- 오늘 상태를 `(r, c, 방향)`으로 바꾸고, `Queue`를 `Deque` + `offerFirst`로 바꾸자 정답이 나왔다.
  (`offerFirst`는 정답과 상관없었다. 아래 note 2 참고)

```java
import java.util.*;

class Solution {

    private int[] dr = {-1, 0, 1, 0};
    private int[] dc = {0,1, 0, -1};
    private int n;

    public int solution(int[][] board) {
        int answer = Integer.MAX_VALUE;
        this.n = board.length;

        Deque<int[]> queue = new ArrayDeque<>();
        int[][][] visited = new int[n][n][4];     // ← 핵심: 방향까지 상태에 넣었다
        for (int i = 0; i < n; i++) {
            for (int j = 0; j < n; j++) {
                Arrays.fill(visited[i][j], Integer.MAX_VALUE);
            }
        }

        // x, y, direction;
        queue.offer(new int[] {0, 0, 1});          // ← 시작은 오른쪽/아래 둘 다 비용 0. 정확하다
        queue.offer(new int[] {0, 0, 2});
        visited[0][0][1] = 0;
        visited[0][0][2] = 0;

        while (!queue.isEmpty()) {
            int[] value = queue.poll();
            int r = value[0];
            int c = value[1];
            int d = value[2];

            int beCost = visited[r][c][d];         // ← 큐가 아니라 배열에서 최신 비용을 꺼낸다. 좋다

            for (int i = 0; i < 4; i++) {
                int nr = r + dr[i];
                int nc = c + dc[i];
                int nd = i;

                if (!border(nr, nc)) continue;
                if (board[nr][nc] == 1) continue;
                if (((i + 2) % 4) == d) continue; // 다시 돌아가는 경우

                if (d == nd) {                     // ← 두 분기가 비용만 다르고 똑같다
                    if (visited[nr][nc][nd] > beCost + 100) {
                        visited[nr][nc][nd] = beCost + 100;
                        queue.offerFirst(new int[] {nr, nc, nd});   // ← offer여도 정답
                    }
                } else {
                    if (visited[nr][nc][nd] > beCost + 600) {
                        visited[nr][nc][nd] = beCost + 600;
                        queue.offerFirst(new int[] {nr, nc, nd});
                    }
                }
            }
        }

        for (int i = 0; i < 4; i++) {
            if (visited[n - 1][n - 1][i] == Integer.MAX_VALUE) continue;   // ← 필요 없다
            answer = Math.min(answer, visited[n - 1][n - 1][i]);
        }

        for (int i = 0; i < n; i++) {              // ← 디버그 출력이 남아 있다. 제출 전에 지운다
            for (int j = 0; j < n; j++) {
                System.out.println("r = " + i + ", c = " + j);
                System.out.println(Arrays.toString(visited[i][j]));
                System.out.println();
            }
        }

        return answer;
    }

    private boolean border(int r, int c) {
        return (r >= 0 && c >= 0 && r < n && c < n);
    }
}
```

내 풀이는 **SPFA**라는 방식이다 (아래 설명). 비용이 줄어들 때마다 큐에 다시 넣으니까 결국 정답에 도달한다.

## 해답 (모범 답안): 상태 (r, c, 방향) + 다익스트라

핵심: **비용이 제각각(100, 600)이면 우선순위 큐로 제일 싼 상태부터 꺼낸다.**

- 상태: `(r, c, 들어온 방향)`. `dist[r][c][d]`는 그 상태까지의 최소 비용이다.
- PQ에 `{비용, r, c, d}`를 넣고 비용이 작은 것부터 꺼낸다.
- 꺼낸 비용이 `dist`보다 크면 이미 더 싼 길로 처리된 **낡은 항목**이니 건너뛴다.
- 비용이 음수가 아니면 **PQ에서 처음 꺼낸 순간 그 상태의 최소 비용이 확정**된다.
  그래서 도착 칸을 처음 꺼내면 바로 답이다.
- 시간: 상태 25 × 25 × 4 = 2,500개, 간선은 상태마다 최대 4개 → `O(E log V)`로 아주 빠르다.

```java
import java.util.*;

class Solution {
    int[] dr = {-1, 0, 1, 0};   // 상, 우, 하, 좌
    int[] dc = {0, 1, 0, -1};

    public int solution(int[][] board) {
        int n = board.length;
        int[][][] dist = new int[n][n][4];
        for (int[][] a : dist)
            for (int[] x : a) Arrays.fill(x, Integer.MAX_VALUE);

        PriorityQueue<int[]> pq = new PriorityQueue<>((a, b) -> a[0] - b[0]);  // {cost, r, c, d}
        dist[0][0][1] = 0;
        dist[0][0][2] = 0;
        pq.offer(new int[]{0, 0, 0, 1});
        pq.offer(new int[]{0, 0, 0, 2});

        while (!pq.isEmpty()) {
            int[] cur = pq.poll();
            int cost = cur[0], r = cur[1], c = cur[2], d = cur[3];

            if (cost > dist[r][c][d]) continue;          // 낡은 항목은 버린다
            if (r == n - 1 && c == n - 1) return cost;   // 처음 꺼낸 도착 = 최소 비용

            for (int i = 0; i < 4; i++) {
                if ((i + 2) % 4 == d) continue;          // 되돌아가기는 손해뿐
                int nr = r + dr[i], nc = c + dc[i];
                if (nr < 0 || nc < 0 || nr >= n || nc >= n || board[nr][nc] == 1) continue;

                int nCost = cost + (i == d ? 100 : 600);
                if (nCost < dist[nr][nc][i]) {
                    dist[nr][nc][i] = nCost;
                    pq.offer(new int[]{nCost, nr, nc, i});
                }
            }
        }
        return -1;   // 문제 조건상 항상 도착 가능
    }
}
```

- 예제 4개(900, 3800, 2100, 3200)가 모두 맞는 것을 확인했다.
- 랜덤 보드 2만 개(N = 3 ~ 25)에서 내 풀이와 결과가 전부 같았다.

### SPFA가 뭐야?

**SPFA (Shortest Path Faster Algorithm)**: 벨만-포드를 큐로 빠르게 만든 최단 경로 알고리즘이다.

1. 시작 상태를 큐에 넣는다.
2. 하나 꺼내서 이웃의 비용을 줄일 수 있으면 줄이고, 그 이웃을 **다시** 큐에 넣는다.
3. 더 이상 줄어드는 게 없어서 큐가 빌 때까지 반복한다.

내 풀이가 정확히 이 구조다. 다익스트라와 비교하면 이렇다.

| | SPFA (내 풀이) | 다익스트라 (모범 답안) |
|---|---|---|
| 자료구조 | 일반 큐 (앞/뒤 상관없음) | 우선순위 큐 |
| 같은 상태 처리 횟수 | **여러 번** (줄어들 때마다 다시) | **한 번** (처음 꺼낼 때 확정) |
| 시간 | 평균은 빠름, 최악 `O(V × E)` | `O(E log V)`로 보장 |
| 음수 간선 | 가능 | 불가능 |
| 도착하자마자 종료 | 불가능 (나중에 더 줄 수 있음) | 가능 |

- **순서가 결과에 영향을 주지 않는다.** 줄어들 때마다 다시 넣으니 언젠가는 전부 최솟값이 된다.
  그래서 `offer`든 `offerFirst`든 답이 같고, 순서는 **속도**만 바꾼다.
- 시험에서는 비용이 음수가 아니면 **다익스트라**를 쓴다. 최악의 경우에도 시간이 보장된다.

## note (오답노트)

### 잘한 점

- 이틀에 걸쳐 끝까지 풀어서 정답을 냈다.
- 시작점에서 오른쪽(1)과 아래(2)를 **둘 다 비용 0**으로 넣었다. 첫 칸에 코너 비용이 붙지 않는다.
- 큐에는 위치와 방향만 넣고 비용은 `visited`에서 꺼냈다. 큐에 낡은 항목이 남아 있어도 항상 최신 최솟값으로 계산된다.
- 되돌아가는 방향을 건너뛰어 불필요한 탐색을 줄였다.

### 1. 상태에 방향을 넣어야 한다 → 어제 90분 손실 (가장 큰 원인)

칸마다 비용 하나(`int[n][n]`)만 저장하면 틀린다.

- (r, c)에 **왼쪽에서 1000원**으로 도착한 경로와 **위에서 1100원**으로 도착한 경로가 있다고 하자.
- 칸 기준으로는 1000원이 더 싸니 1100원 경로를 버린다.
- 그런데 다음에 **아래로** 가야 하면 1000원 경로는 꺾어서 +600 = 1600원,
  1100원 경로는 직진이라 +100 = 1200원이다. **버린 경로가 더 쌌다.**
- 즉 **같은 칸이라도 방향이 다르면 다른 상태**다. 비용 비교는 같은 상태끼리만 해야 한다.

반례 (직접 확인): 칸마다 비용 하나만 두면 3300, 정답은 3000.

```
{{0,0,0,0,0},
 {0,1,0,1,0},
 {0,0,1,0,0},
 {1,0,0,0,1},
 {0,1,1,0,0}}
```

- 프로그래머스 예제 4개는 칸 하나짜리 방식으로도 다 통과한다. **예제가 맞아도 상태 정의는 따로 의심**해야 한다.
- 수평/수직 2상태(`[n][n][2]`)로 해도 정답이다. 코너 비용은 **축이 바뀌는지**에만 달려 있기 때문이다.
  핵심은 4방향이냐 2축이냐가 아니라 **방향 정보를 상태에 넣었느냐**다.

### 2. "앞에 넣어야 한다"는 착각이다

- 오늘 `Queue`를 `Deque` + `offerFirst`로 바꾸자 정답이 나와서 그게 원인처럼 보였다.
- 직접 비교해 보니 `offer`(뒤에 넣기)도 결과가 완전히 같았다 (랜덤 보드 2만 개).
- 내 풀이는 SPFA라서 넣는 순서가 정답에 영향을 주지 않는다. 진짜 원인은 note 1의 상태 정의다.
- **0-1 BFS**(비용 0은 앞, 1은 뒤)와 헷갈리지 말 것. 0-1 BFS는 비용이 0과 1일 때만 쓴다.
  이 문제는 100과 600이라 해당하지 않는다.
- 교훈: **두 가지를 동시에 바꿔서 맞았으면, 어느 쪽이 원인인지 하나씩 되돌려 확인**한다.

### 3. 비용이 다르면 BFS가 아니라 다익스트라

| 간선 비용 | 도구 |
|---|---|
| 전부 같음 (1) | BFS |
| 0 또는 1 | 0-1 BFS (덱) |
| 양수, 여러 값 | **다익스트라 (PQ)** |

- 이 문제는 100 / 600 → 다익스트라. 상태 확장 `(r, c, 방향)`은 셋 다에 그대로 붙는다.
- 개념: `Concepts/02-bfs-dfs.md` 9. "간선 비용이 0과 1뿐이면", "비용이 제각각이면: 다익스트라".

### 4. 작은 것들

- **디버그 `println` 제출 전 삭제.** n² × 3줄 출력이라 시험에서는 시간 초과 위험이 있다.
- 비용만 다른 두 분기는 합친다.
  ```java
  int cost = beCost + (d == nd ? 100 : 600);
  ```
- 마지막 `MAX_VALUE` 체크는 필요 없다. `Math.min`이 알아서 처리한다.

### 오늘 외울 것

1. **같은 칸이라도 방향이 다르면 다른 상태.** 지금 비싸도 나중에 싸질 수 있으면 그 정보를 상태에 넣는다.
2. 비용이 **양수 여러 값이면 다익스트라**: PQ, `cost > dist`면 건너뛰기, 처음 꺼낸 도착 = 답.
3. "줄면 다시 넣기"(SPFA)는 **순서와 상관없이 정답**이다. 앞에 넣기는 원인이 아니었다.
4. 두 가지를 동시에 고쳐서 맞았으면 **하나씩 되돌려서 진짜 원인**을 확인한다.
5. **예제가 다 맞아도 상태 정의가 틀릴 수 있다.** 갈림길에서 비싼 경로를 버려도 되는지 따져 본다.
