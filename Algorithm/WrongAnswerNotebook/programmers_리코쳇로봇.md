# 리코쳇 로봇 (Lv2)

## 문제

<https://school.programmers.co.kr/learn/courses/30/lessons/169199>

- R 에서 출발해 G 에 **멈추는** 최소 이동 횟수. 불가능하면 -1.
- 한 번 움직이면 벽(D) 또는 보드 끝에 부딪힐 때까지 미끄러진다.
- G 를 **지나치기만 하면** 도착이 아니다.
- 보드 크기 3 ~ 100.

## 내 풀이 (2026-12-16, 정답)

```java
import java.util.*;

class Solution {
    public int solution(String[] board) {
        int x = board.length;
        int y = board[0].length();

        int[][] answer = init(x, y);
        char[][] map = makeMap(board);

        Pair g = find(board, "G");
        Pair r = find(board, "R");

        Pair[] direction =  new Pair[4];
        direction[0] = new Pair(1, 0); // ->
        direction[1] = new Pair(0, 1); // ^
        direction[2] = new Pair(-1, 0); // <-
        direction[3] = new Pair(0, -1); // v

        Queue<Pair> queue = new LinkedList<Pair>();
        queue.add(r);

        mark(answer, r, 0);
        while (!queue.isEmpty()) {
            Pair now = queue.poll();

            for (int i = 0; i < 4; i++) {
                Pair end = go(map, answer, now, direction[i]);
                if (end != null) {
                    if (answer[end.getX()][end.getY()] == -1) {
                        queue.add(end);
                    }

                    mark(answer, end, answer[now.getX()][now.getY()] + 1);
                }
            }
        }

        return answer[g.getX()][g.getY()];
    }

    private Pair go(char[][] map, int[][] answer, Pair now, Pair direction) {
        int dirX = direction.getX();
        int dirY = direction.getY();

        int nowX = now.getX();
        int nowY = now.getY();

        if (dirX != 0) {
            for (int i = 1; i < 101; i++) {
                int move = nowX + dirX * i;
                if (move >= -1 && move <= map.length) {
                    if (move == -1 || move == map.length || (map[move][nowY] == 'D')) {
                        return new Pair(nowX + dirX * (i - 1), nowY);
                    }
                }
            }
        } else {
            for (int i = 1; i < 101; i++) {
                int move = nowY + dirY * i;
                if (move >= -1 && move <= map[0].length) {
                    if (move == -1 || move == map[0].length || (map[nowX][move] == 'D')) {
                        return new Pair(nowX, nowY + dirY * (i - 1));
                    }
                }
            }
        }

        return null;
    }

    private void mark(int[][] answer, Pair pair, int value) {
        if (answer[pair.getX()][pair.getY()] == -1 || answer[pair.getX()][pair.getY()] > value) {
            answer[pair.getX()][pair.getY()] = value;
        }
    }

    private int[][] init(int x, int y) {
        int[][] map = new int[x][y];
        for (int i = 0; i < x; i++) {
            Arrays.fill(map[i], -1);
        }
        return map;
    }

    private char[][] makeMap(String[] board) {
        int y = board[0].length();
        int x = board.length;
        char[][] map = new char[x][y];
        for (int i = 0; i < x; i++) {
            map[i] = board[i].toCharArray();
        }
        return map;
    }

    private Pair find(String[] board, String c) {
        for (int i = 0; i < board.length; i++) {
            int gIndex = board[i].indexOf(c);
            if(gIndex != -1) {
                return new Pair(i, gIndex);
            }
        }
        return null;
    }

    class Pair {
        int x;
        int y;

        public Pair(int x, int y) {
            this.x = x;
            this.y = y;
        }
        public int getX() { return x; }
        public int getY() { return y; }
    }
}
```

## 해답 (모범 답안)

핵심: **노드 = 멈출 수 있는 칸, 간선 = 한 번 미끄러지기** 로 보면 평범한 BFS.
BFS 의 일반 격자 문제와 다른 점은 "한 칸 이동" 대신 "벽까지 while 로 미끄러지기" 하나뿐.

```java
import java.util.*;

class Solution {
    public int solution(String[] board) {
        int n = board.length, m = board[0].length();
        int[] dx = {-1, 1, 0, 0};   // 상 하
        int[] dy = {0, 0, -1, 1};   // 좌 우
        int[][] dist = new int[n][m];
        for (int[] row : dist) Arrays.fill(row, -1);   // -1 = 미방문 겸 도달 불가

        Deque<int[]> q = new ArrayDeque<>();
        for (int i = 0; i < n; i++) {
            int j = board[i].indexOf('R');
            if (j != -1) { q.add(new int[]{i, j}); dist[i][j] = 0; }
        }

        while (!q.isEmpty()) {
            int[] cur = q.poll();
            int x = cur[0], y = cur[1];
            if (board[x].charAt(y) == 'G') return dist[x][y];   // 꺼낸 순간이 최단

            for (int d = 0; d < 4; d++) {
                int nx = x, ny = y;
                // 다음 칸이 막혔으면 멈춘다
                while (true) {
                    int tx = nx + dx[d], ty = ny + dy[d];
                    if (tx < 0 || ty < 0 || tx >= n || ty >= m
                            || board[tx].charAt(ty) == 'D') break;
                    nx = tx; ny = ty;
                }
                if (dist[nx][ny] == -1) {           // 첫 방문만
                    dist[nx][ny] = dist[x][y] + 1;
                    q.add(new int[]{nx, ny});
                }
            }
        }
        return -1;
    }
}
```

- 복잡도: 칸 10⁴ × 4방향 × 미끄러짐 최대 100 ≈ 4×10⁶ → 충분.
- 예제 1 → 7, 예제 2 → -1 확인.

## note (오답노트)

### 잘한 점

- 문제를 **멈춘 칸 그래프 + BFS** 로 바로 모델링했다. 이 문제의 핵심.
- 멈춘 칸만 큐에 넣으니 "G 를 지나치면 도착 아님" 조건이 저절로 처리된다.
- `-1` 로 채운 배열 하나로 **방문 체크 + 도달 불가 시 -1 반환** 을 함께 처리.

### 1. 방향 주석이 틀렸다 — x 가 행(row) 이면 (1, 0) 은 ↓

| 내 주석 | 실제 (x = 행, y = 열) |
|---|---|
| `(1, 0)` → | **↓** |
| `(0, 1)` ^ | **→** |
| `(-1, 0)` ← | **↑** |
| `(0, -1)` v | **←** |

- 이번 문제는 4방향을 다 쓰니 결과에 영향 없음.
- **방향 순서·회전이 중요한 문제** (로봇 청소기, 뱀, 시계 방향 회전) 에서는 바로 오답.
- 시험에서는 고정 템플릿으로 외워 쓴다.

```java
int[] dx = {-1, 1, 0, 0};  // 상 하
int[] dy = {0, 0, -1, 1};  // 좌 우
// 회전이 필요하면 시계 방향 순서: 상 우 하 좌
int[] dx = {-1, 0, 1, 0};
int[] dy = {0, 1, 0, -1};  // 오른쪽 회전 d = (d + 1) % 4
```

### 2. `go()` 가 불필요하게 복잡하다 — while 하나로 끝

- `dirX != 0` 으로 나눠 **같은 로직을 두 번** 작성.
- `i < 101` 매직 넘버 (보드 최대 100 에 의존).
- `move >= -1 && move <= map.length` 는 **항상 참** → 의미 없는 검사.
- 실제로 null 을 반환하는 경우가 없는데 호출부에서 null 체크.
- 매개변수 `answer` 는 받기만 하고 안 씀.

```java
// "다음 칸" 을 보고 막혔으면 멈춘다
int nx = x, ny = y;
while (true) {
    int tx = nx + dx[d], ty = ny + dy[d];
    if (tx < 0 || ty < 0 || tx >= n || ty >= m || map[tx][ty] == 'D') break;
    nx = tx; ny = ty;
}
```

### 3. BFS 는 첫 방문이 최단 — `mark()` 의 최솟값 비교는 필요 없다

- 간선 가중치가 모두 1 이면 BFS 는 **처음 방문한 순간의 거리가 최단 거리**.
- 이미 방문한 칸에 `mark()` 를 다시 불러도 값이 더 작아질 일이 없음 → 그냥 무시.
- "더 작으면 갱신" 은 **다익스트라** 의 패턴. 둘을 섞으면 헷갈린다.

| | BFS | 다익스트라 |
|---|---|---|
| 가중치 | 모두 같음 (1) | 다름 |
| 확정 시점 | 큐에 **넣을 때** | 큐에서 **꺼낼 때** |
| 갱신 | 첫 방문만 (`dist == -1`) | 더 작으면 갱신 |

### 4. 목표에 도착하면 바로 반환

- 큐에서 꺼낸 칸이 G 면 `return dist[x][y]`.
- 성능 차이는 없지만 의도가 분명하고, 마지막에 G 좌표를 따로 찾을 필요가 없다.

### 5. 구조 — 주차 요금 계산과 같은 이야기

- `Pair` 가 **non-static inner class** → 객체마다 바깥 `Solution` 참조를 들고 다님. `static class` 또는 `int[]{x, y}`.
- getter 는 시험에서 타이핑만 늘린다 → 필드 직접 접근.
- 이름: `answer` 는 사실 `dist`, `init()` 의 지역변수 `map` 은 `char[][] map` 과 이름이 겹친다.
- `find()` 는 `board`(String), 나머지는 `map`(char[][]) → 하나로 통일.
- `new LinkedList<Pair>()` → `new ArrayDeque<>()` (더 빠르고 `<>` 로 충분).
- 결과: 코드 길이 절반 이하. **180분 2문제** 에서 이 차이가 크다.

### 오늘 외울 것

1. `dx = {-1, 1, 0, 0}, dy = {0, 0, -1, 1}` — x 는 행, 위가 -1
2. 미끄러지기: `while (true) { 다음 칸 막혔으면 break; 한 칸 이동 }`
3. BFS 는 **첫 방문 = 최단**, `dist == -1` 일 때만 넣는다
4. `dist` 를 `-1` 로 채우면 방문 배열 + 도달 불가 답이 한 번에
5. 큐는 `ArrayDeque`, 좌표는 `int[]`
