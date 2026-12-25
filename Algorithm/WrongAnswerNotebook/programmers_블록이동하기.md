# 블록 이동하기 (Lv3, 2020 카카오 공채)

## 문제

<https://school.programmers.co.kr/learn/courses/30/lessons/60063>

- N × N 격자. 0은 빈칸, 1은 벽. **두 칸짜리 로봇**이 (0,0)-(0,1)에서 가로로 출발한다.
- 1초에 하나: 상하좌우로 한 칸 이동하거나, 두 칸 중 하나를 축으로 90도 회전한다.
- 회전할 때 축이 아닌 칸이 **대각선으로 지나는 칸**에도 벽이 없어야 한다.
- 로봇의 두 칸 중 하나가 (N-1, N-1)에 닿는 최소 시간을 구한다. 5 ≤ N ≤ 100.

## 내 풀이 (2026-12-25, 정답)

- 180분 모의고사(표 병합 + 블록 이동하기) 안에는 못 풀었다. 그 뒤 이어서 풀어 **총 120분**에 정답.
- Lv3 상한 90분을 30분 넘었다.

```java
import java.util.*;

class Solution {

    // r, n, d                                    // ← (r, c, d) 오타. d: 1 = 가로, 2 = 세로
    int[][] map;
    int[][][] visitied;
    // 0~3 이동, 4~7 가로일 때 회전, 8~11 세로일 때 회전
    int[] dr = new int[]{-1, 0, 1, 0,  0, -1, 0, -1,  0, 0,  1, 1};
    int[] dc = new int[]{ 0, 1, 0, -1, 0,  0, 1,  1, -1, 0, -1, 0};
    int[] dd = new int[]{0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1};
    int[] ifdr = new int[]{0,0,0,0, 1, -1, 1, -1,  1, 1,  0, 0};   // 회전할 때 비어야 하는 칸
    int[] ifdc = new int[]{0,0,0,0, 1,  1, 0,  0, -1, 1, -1, 1};
    int n;

    // 회전 정의하기                               // ← 코드 전에 8가지를 글로 다 적었다. 좋다
    // 4:0,0,1 -> 왼쪽기준선 (1,1)이 0이여야함 = 0,0,2
    // 5:0,0,1 -> 왼쪽기준선 (-1,1)이 0이여야함 = -1,0,2
    // 6:0,0,1 -> 오른쪽기준선 (1,0)이 0이여야함 = 0,1,2
    // 7:0,0,1 -> 오른쪽기준선 (-1,0)이 0이여야함 = -1,1,2
    // 8:0,0,2 -> 위기준 (1, -1)이 0이여야함 = 0,-1,1
    // 9:0,0,2 -> 위기준 (1, 1)이 0이여야함 = 0,0,1
    // 10:0,0,2 -> 아래기준 (0, -1)이 0이여야함 = 1,-1,1
    // 11:0,0,2 -> 아래기준 (0, 1)이 0이여야함 = 1,0,1

    public int solution(int[][] board) {
        // bfs + 상태
        map = board;
        n = board.length;
        visitied = new int[n][n][3];
        for (int i = 0; i < n; i++) {
            for (int j = 0; j < n; j++) {
                Arrays.fill(visitied[i][j], Integer.MAX_VALUE);
            }
        }
        Queue<int[]> queue = new ArrayDeque<int[]>();
        queue.offer(new int[]{0,0,1});
        visitied[0][0][1] = 0;

        while(!queue.isEmpty()) {
            int[] q = queue.poll();
            int r = q[0];
            int c = q[1];
            int d = q[2];

            if (visitied[n-2][n-1][2] != Integer.MAX_VALUE
                || visitied[n-1][n-2][1] != Integer.MAX_VALUE) break;

            for (int i = 0; i < 12; i++) {
                if (i > 3 && i < 8 && d != 1) continue;      // ← 번호로 이동/회전을 구분
                if (i > 7 && i < 12 && d != 2) continue;

                int nr = r + dr[i];
                int nc = c + dc[i];
                int nd = d;
                if (dd[i] == 0) nd = d;
                else if (dd[i] == 1 && d == 1) nd = 2;
                else if (dd[i] == 1 && d == 2) nd = 1;

                if (!border(nr, nc, nd)) continue;
                if (!canMove(nr, nc, nd)) continue;
                if (visitied[nr][nc][nd] != Integer.MAX_VALUE) continue;
                if (i > 3 && !canRotate(r + ifdr[i], c + ifdc[i])) continue;

                queue.offer(new int[]{nr, nc, nd});
                visitied[nr][nc][nd] = visitied[r][c][d] + 1;
            }
        }

        return Math.min(visitied[n-2][n-1][2], visitied[n-1][n-2][1]);
    }

    private boolean canRotate(int r, int c) {
        if (r >= 0 && c >= 0 && r < n && c < n && map[r][c] == 0) return true;
        return false;
    }

    private boolean canMove(int r, int c, int d) {
        int nr = r + dr[d];                                  // ← dr[1] = 우, dr[2] = 하 를 d로 재사용
        int nc = c + dc[d];
        if (map[r][c] == 0 && map[nr][nc] == 0) return true;

        return false;
    }

    private boolean border(int r, int c, int d) {
        int nr = r + dr[d];
        int nc = c + dc[d];
        if (r >= 0 && c >= 0 && nr >= 0 && nc >= 0
            && r < n && c < n && nr < n && nc < n) return true;
        return false;
    }
}
```

## 해답 (모범 답안): 상태 (r, c, 모양) BFS

핵심 두 가지:

1. **로봇의 자세 하나 = 상태 하나.** 왼쪽/위 칸 `(r, c)`와 모양 `d`(가로/세로)만 있으면 된다.
   상태는 100 × 100 × 2 = 2만 개이고, 이동·회전 비용이 모두 1초라 BFS다.
2. **옆의 두 칸이 모두 비어 있으면, 그쪽으로 축 2개 모두 회전할 수 있다.**

```
가로 로봇 A B가 위로 회전할 때

  X Y        A가 축: B가 X로 간다. Y를 지나간다 → X, Y가 비어야 함
  A B        B가 축: A가 Y로 간다. X를 지나간다 → X, Y가 비어야 함
```

축이 달라도 **조건이 같다**. 그래서 8가지를 외우지 않고 "위/아래(또는 좌/우) 두 칸이 비었나?"만 보면 된다.

```java
import java.util.*;

class Solution {
    int n;
    int[][] board;
    int[][][] dist;                       // dist[r][c][d], -1 = 미방문
    Deque<int[]> q = new ArrayDeque<>();

    // 상태: (r, c)는 왼쪽/위 칸. d = 0 가로 (r, c+1), d = 1 세로 (r+1, c)
    public int solution(int[][] board) {
        this.board = board;
        n = board.length;
        dist = new int[n][n][2];
        for (int[][] a : dist) for (int[] b : a) Arrays.fill(b, -1);

        push(0, 0, 0, 0);

        while (!q.isEmpty()) {
            int[] cur = q.poll();
            int r = cur[0], c = cur[1], d = cur[2];
            int nd = dist[r][c][d] + 1;

            // 두 칸 중 하나가 (n-1, n-1)이면 도착
            if (d == 0 && r == n - 1 && c + 1 == n - 1) return nd - 1;
            if (d == 1 && r + 1 == n - 1 && c == n - 1) return nd - 1;

            // 1. 평행 이동
            push(r - 1, c, d, nd);
            push(r + 1, c, d, nd);
            push(r, c - 1, d, nd);
            push(r, c + 1, d, nd);

            // 2. 회전: 옆의 두 칸이 모두 비어 있으면, 그쪽으로 축 2개 모두 회전 가능
            if (d == 0) {
                for (int s = -1; s <= 1; s += 2) {            // 위, 아래
                    if (!ok(r + s, c) || !ok(r + s, c + 1)) continue;
                    int top = Math.min(r, r + s);
                    push(top, c, 1, nd);                      // 왼쪽 칸이 축
                    push(top, c + 1, 1, nd);                  // 오른쪽 칸이 축
                }
            } else {
                for (int s = -1; s <= 1; s += 2) {            // 왼쪽, 오른쪽
                    if (!ok(r, c + s) || !ok(r + 1, c + s)) continue;
                    int left = Math.min(c, c + s);
                    push(r, left, 0, nd);                     // 위 칸이 축
                    push(r + 1, left, 0, nd);                 // 아래 칸이 축
                }
            }
        }
        return -1;                                            // 문제 조건상 오지 않음
    }

    // 두 칸이 모두 비었고 첫 방문이면 기록하고 큐에 넣는다
    void push(int r, int c, int d, int v) {
        int r2 = d == 0 ? r : r + 1;
        int c2 = d == 0 ? c + 1 : c;
        if (!ok(r, c) || !ok(r2, c2) || dist[r][c][d] != -1) return;
        dist[r][c][d] = v;
        q.offer(new int[]{r, c, d});
    }

    boolean ok(int r, int c) {
        return r >= 0 && c >= 0 && r < n && c < n && board[r][c] == 0;
    }
}
```

- 예제 → `7` (두 풀이 모두 확인).
- 랜덤 보드 20만 개(N = 5 ~ 10)에서 내 풀이와 결과가 전부 같았다.
- N = 100 빈 보드에서 두 풀이 모두 몇 ms. 속도 차이는 의미 없다.

## note (오답노트)

### 잘한 점

- **상태를 `(r, c, 모양)`으로 바로 잡았다.** 경주로 건설에서 90분을 잃은 바로 그 지점이다. 이번에는 통과했다.
- 두 칸을 다 저장하지 않고 **왼쪽/위 칸 하나를 기준**으로 정했다. 같은 자세가 두 상태로 갈라지지 않는다.
- 회전 8가지를 **코드 전에 글로** 적었고, 8개 모두 정확하다.
- 첫 방문만 큐에 넣었다. 리코쳇 로봇 때 섞었던 "더 작으면 갱신"이 없다.
- `border` → `canMove` 순서라 범위 밖 접근이 없다.

### 1. 경우를 나열하기 전에 공통 조건을 찾는다 (가장 큰 개선점)

- 내 방식: 회전 8가지 × (dr, dc, ifdr, ifdc) = **손으로 맞춰야 하는 숫자 32개**.
  하나만 틀려도 오답이고, 어느 숫자가 틀렸는지 눈에 안 보인다.
- 모범 답안: "옆 두 칸이 비었나?" 조건 하나로 회전 2개씩 처리한다. 숫자표가 없다.
- 기둥과 보의 "삭제 때 이웃 7칸 나열"과 같은 종류다. 이번에는 맞았지만 비싼 방법이다.
- 방법: 한쪽 방향(가로 → 위)의 축 2개만 **그림으로** 그린다. 필요한 빈칸이 같은지 비교한다.

### 2. 인덱스 번호에 뜻을 숨기지 않는다

```java
if (i > 3 && i < 8 && d != 1) continue;   // △ 4~7이 무엇인지 기억해야 한다
if (i > 7 && i < 12 && d != 2) continue;
```

- 배열 하나에 이동과 회전을 섞어서 번호로 다시 나누는 코드가 생겼다.
- **이동 for문과 회전 for문을 따로** 쓰면 이 두 줄과 `dd` 배열이 없어진다.
- 모양 뒤집기는 `d`가 1/2면 `nd = 3 - d`, 0/1이면 `nd = 1 - d` 한 줄이다.

### 3. 검사 + 방문 + offer는 메서드 하나로 (`push`)

- 이동 4개와 회전 4개가 모두 "두 칸이 비었고 첫 방문이면 넣는다"로 끝난다.
- `push(r, c, d, v)` 하나로 모으면 회전 코드는 **어디로 가는지**만 적으면 된다.
- `border`와 `canMove`는 `ok(r, c)`를 두 번 부르면 합쳐진다. `canRotate`는 이미 그 `ok`와 같은 코드다.

### 4. 작은 것들

- 도착 검사는 **꺼낸 상태**로 하고 바로 `return`한다. 내 방식(도착 칸 2개를 매번 확인하고 break)도 정답이다.
- `visitied` → 오타이고, 실제 뜻은 `dist`다. 미방문은 `-1`로 채우면 `MAX_VALUE` 비교가 짧아진다.
- `d`를 0/1로 두면 `[n][n][2]`로 충분하다. 지금은 `[..][0]`이 안 쓰인다.
- `if (조건) return true; return false;` → `return 조건;` (기둥과 보에 이어 2회째)

### 오늘 외울 것

1. 물체가 두 칸이면 상태는 **기준 칸 + 모양**. 비용이 모두 1이면 그대로 BFS.
2. 회전: **옆 두 칸이 비면 그쪽으로 축 2개 모두 가능.**
3. 경우가 8개로 늘어나면 멈추고 **그림 하나로 공통 조건**부터 찾는다.
4. 이동과 회전은 for문을 나누고, 넣는 일은 `push` 하나로 모은다.
