# 기둥과 보 설치 (Lv3)

## 문제

<https://school.programmers.co.kr/learn/courses/30/lessons/60061>

- n × n 벽면에 기둥과 보를 설치하거나 삭제한다. `[x, y, a(0 기둥, 1 보), b(0 삭제, 1 설치)]`
- 기둥은 (x, y)에서 위로 한 칸, 보는 (x, y)에서 오른쪽으로 한 칸이다.
- 기둥이 설 수 있는 경우: 바닥 위, 보의 한쪽 끝 위, 다른 기둥 위.
- 보가 설 수 있는 경우: 한쪽 끝이 기둥 위, 양쪽 끝이 다른 보와 연결.
- 규칙에 어긋나는 설치·삭제는 무시한다. 결과는 x → y → 기둥 먼저 순서로 반환한다.
- 5 ≤ n ≤ 100, 명령 ≤ 1,000.

## 내 풀이 (2026-12-20, 정답)

- 걸린 시간: 금 14~19시 + 1시간 30분, 토 2시간, 일 30분. **약 9시간**.
- 틀렸던 이유: 보를 삭제할 때 그 보 위의 기둥 `(x, y)`를 검사해야 하는데
  `(x + dx[1], y + dy[1])`을 검사했다. 로직은 맞았고 오프셋 하나가 틀렸다.

```java
import java.util.*;

class Solution {

    // x, y, a
    private boolean[][][] map;
    private int n;

    private int[] dx = {0, 1, 0, -1};
    private int[] dy = {1, 0, -1, 0};

    public int[][] solution(int n, int[][] build_frame) {
        this.map = new boolean[n + 1][n + 1][2];
        this.n = n;

        for (int i = 0; i < build_frame.length; i++) {
            if (build_frame[i][3] == 0) {
                delete(build_frame[i]);
            } else if (build_frame[i][3] == 1) {
                add(build_frame[i]);
            }
        }

        return getAnswer();
    }

    private void add(int[] build) {
        int x = build[0];
        int y = build[1];

        if (build[2] == 0) { // 기둥 세울때
            if (validBarForAdd(x, y)) {
                map[build[0]][build[1]][build[2]] = true;
            }
        } else if (build[2] == 1) { // 보 세울때
            if (validBoForAdd(x, y)) {
                map[build[0]][build[1]][build[2]] = true;
            }
        }
    }

    private void delete(int[] build) {
        map[build[0]][build[1]][build[2]] = false;

        int x = build[0];
        int y = build[1];

        if (build[2] == 0) { // 기둥 삭제
            if (validBarForDeletion(x + dx[0], y + dy[0])
                && validBoForDeletion(x + dx[0] + dx[3], y + dy[0] + dy[3])
                && validBoForDeletion(x + dx[0], y + dy[0])) {
                return;
            }
        } else if (build[2] == 1) { // 보 삭제
            if (validBarForDeletion(x, y)               // ← 처음엔 x + dx[1], y + dy[1] 로 적었다
                && validBarForDeletion(x + dx[1], y + dy[1])
                && validBoForDeletion(x + dx[3], y + dy[3])
                && validBoForDeletion(x + dx[1], y + dy[1])) {
                return;
            }
        }
        map[build[0]][build[1]][build[2]] = true;
    }

    private boolean validBarForAdd(int x, int y) {
        if (y == 0
            || (checkBar(x + dx[2], y + dy[2]))
            || (checkBo(x + dx[3], y + dy[3]))
            || (checkBo(x, y))) {
            return true;
        }
        return false;
    }

    private boolean validBoForAdd(int x, int y) {
        if ((checkBar(x + dx[2], y + dy[2]))
            || (checkBar(x + dx[1] + dx[2], y + dy[1] + dy[2]))
            || (checkBo(x + dx[3], y + dy[3])
                && checkBo(x + dx[1], y + dy[1]))) {
            return true;
        }
        return false;
    }

    private boolean validBoForDeletion(int x, int y) {
        if (checkBo(x, y)) {
            if ((checkBo(x + dx[3], y + dy[3])
                && checkBo(x + dx[1], y + dy[1]))
                || (checkBar(x + dx[2], y + dy[2]))
                || (checkBar(x + dx[1] + dx[2], y + dy[1] + dy[2]))) {
                return true;
            }
            return false;
        }
        return true;
    }

    private boolean validBarForDeletion(int x, int y) {
        if (checkBar(x, y)) {
            if ((checkBo(x, y))
                || checkBo(x + dx[3], y + dy[3])
                || (checkBar(x + dx[2], y + dy[2]))) {
                return true;
            }
            return false;
        }
        return true;
    }

    private boolean checkBo(int x, int y) {
        return borderBo(x,y) && map[x][y][1];
    }

    private boolean checkBar(int x, int y) {
        return borderBar(x,y) && map[x][y][0];
    }

    private int[][] getAnswer() {
        Queue<int[]> queue = new ArrayDeque<int[]>();
        for (int i = 0; i < map.length; i++) {
            for (int j = 0; j < map[i].length; j++) {
                if (map[i][j][0]) {
                    queue.add(new int[] {i, j, 0});
                }
                if (map[i][j][1]) {
                    queue.add(new int[] {i, j, 1});
                }
            }
        }

        int size = queue.size();
        int[][] ret = new int[size][3];
        for (int i = 0; i < size; i++) {
            ret[i] = queue.poll();
        }
        return ret;
    }

    private boolean borderBo(int x, int y) {
        if (x >= 0 && x < n && y > 0 && y <= n) {
            return true;
        }
        return false;
    }

    private boolean borderBar(int x, int y) {
        if (x >= 0 && x <= n && y >= 0 && y < n) {
            return true;
        }
        return false;
    }
}
```

## 해답 (모범 답안)

핵심: **"일단 바꿔 보고, 안 되면 되돌린다"**. 판정 함수는 `canStand` 하나만 둔다.

- 설치: 놓은 뒤 그 구조물 하나만 `canStand`로 확인한다.
- 삭제: 지운 뒤 **남은 구조물 전부**를 `canStand`로 다시 확인한다.
- 시간: 명령 1,000 × 칸 101 × 101 × 2 ≈ 2,000만 번 → 충분하다.
  (개념: `Concepts/00-complexity.md`, 1억 번 ≈ 1초)

```java
import java.util.*;

class Solution {
    boolean[][] pillar, beam;
    int n;

    public int[][] solution(int n, int[][] build_frame) {
        this.n = n;
        pillar = new boolean[n + 1][n + 1];
        beam = new boolean[n + 1][n + 1];

        for (int[] b : build_frame) {
            int x = b[0], y = b[1], type = b[2], cmd = b[3];
            boolean[][] target = (type == 0) ? pillar : beam;

            target[x][y] = (cmd == 1);           // 일단 바꿔 본다
            boolean ok = (cmd == 1) ? canStand(x, y, type) : allStand();
            if (!ok) target[x][y] = (cmd == 0);  // 안 되면 되돌린다
        }

        List<int[]> list = new ArrayList<>();
        for (int x = 0; x <= n; x++)
            for (int y = 0; y <= n; y++) {
                if (pillar[x][y]) list.add(new int[]{x, y, 0});
                if (beam[x][y]) list.add(new int[]{x, y, 1});
            }
        return list.toArray(new int[0][]);
    }

    boolean allStand() {
        for (int x = 0; x <= n; x++)
            for (int y = 0; y <= n; y++) {
                if (pillar[x][y] && !canStand(x, y, 0)) return false;
                if (beam[x][y] && !canStand(x, y, 1)) return false;
            }
        return true;
    }

    boolean canStand(int x, int y, int type) {
        if (type == 0) {   // 기둥: 바닥 / 아래 기둥 / 왼쪽 보의 끝 / 이 칸 보의 시작
            return y == 0 || isPillar(x, y - 1) || isBeam(x - 1, y) || isBeam(x, y);
        }
        // 보: 왼쪽 끝 아래 기둥 / 오른쪽 끝 아래 기둥 / 양옆 보
        return isPillar(x, y - 1) || isPillar(x + 1, y - 1)
            || (isBeam(x - 1, y) && isBeam(x + 1, y));
    }

    boolean isPillar(int x, int y) { return x >= 0 && y >= 0 && x <= n && y <= n && pillar[x][y]; }
    boolean isBeam(int x, int y)   { return x >= 0 && y >= 0 && x <= n && y <= n && beam[x][y]; }
}
```

- 예제 1, 예제 2 모두 기대값과 같은 것을 확인했다.

## note (오답노트)

### 잘한 점

- 좌표 해석(기둥은 위로, 보는 오른쪽으로)과 설치 조건이 모두 정확했다.
- 경계 처리도 맞았다. 보는 `y > 0`, `x < n`, 기둥은 `y < n`.
- 결과 순서(x → y → 기둥 먼저)를 반복문 순서만으로 맞췄다. 정렬이 필요 없다.
- 삭제 때 "영향받는 이웃만 검사"하는 방식으로 끝까지 맞힌 것 자체는 정확한 분석이다.

### 1. 정해진 몇 칸을 볼 때는 방향 배열을 쓰지 않는다 (2회째)

```java
validBarForDeletion(x + dx[1], y + dy[1])   // X 무슨 칸인지 머릿속에서 번역해야 한다
isPillar(x + 1, y)                           // O 한눈에 "오른쪽 칸 기둥"
```

- 방향 배열은 **4방향을 for문으로 돌 때**만 쓴다 (BFS, 시뮬레이션 이동).
- "왼쪽 아래 기둥", "오른쪽 보"처럼 **정해진 칸**은 `x - 1`, `y + 1`로 직접 쓴다.
- `x + dx[1] + dx[2]` 같은 코드는 틀려도 눈에 안 띈다. 이번 9시간이 그 대가였다.
- 리코쳇 로봇(방향 배열 주석 착각)에 이어 두 번째다. `07-common-mistakes.md` 10-3.

### 2. 삭제 검사 = 지우고 전체 재검사

- 내 방식: 삭제할 때 영향받는 이웃을 경우마다 나열했다. 기둥은 3곳, 보는 4곳이다.
  → 나열할 칸이 7개, 실수할 곳도 7개.
- 또 설치용(`validBarForAdd`)과 삭제용(`validBarForDeletion`)이 거의 같은 내용으로 두 벌이다.
- 모범 답안: 지운 뒤 **남은 것 전부**를 같은 `canStand`로 검사한다. 판정 규칙이 한 곳에만 있다.
- 이렇게 할 수 있는지는 **제약으로 판단**한다. 1,000 × 2만 ≈ 2,000만 번이면 된다.
- `07-common-mistakes.md` 18.

### 3. 코드를 쓰기 전에 제약을 계산했다면

- 처음에 "전체 재검사해도 되나?"를 계산했으면 이웃 나열 방식을 고를 이유가 없었다.
- 순서: **제약 확인 → 가장 단순한 방법이 시간 안에 되는지 계산 → 되면 그걸로**.
- 더 빠른 방법은 단순한 방법이 시간 초과일 때만 고민한다.

### 4. 오답이 나오면: 손 추적 10분, 문제당 상한 90분

- 로직이 맞는데 틀리면 대부분 **오프셋, 경계, 복붙** 실수다.
- 구조물 2~3개짜리 작은 예시를 종이에 그리고, 케이스(기둥 삭제 / 보 삭제)마다 코드를 한 줄씩 따라간다.
  이번 버그는 "보 삭제 → 그 보 위의 기둥" 한 경우만 따라가 봤어도 나왔다.
- 90분이 넘으면 멈추고 해설의 핵심만 본다. 다음 날 해설 없이 처음부터 다시 푼다.
- 시험은 180분에 2문제다. 한 문제에 9시간을 쓰는 연습은 시험 감각을 망친다.

### 5. 작은 것들

- `Bar` / `Bo` → 기둥·보를 영어와 한국어 발음으로 섞어 이름을 지었다. `pillar` / `beam`처럼 한쪽으로 맞춘다.
- `if (조건) return true; return false;` → `return 조건;`
- 결과를 모을 때 `Queue` + 크기 세기 + `poll` 대신 `List` + `toArray(new int[0][])`.
- `map[x][y][a]` 3차원보다 `pillar[][]`, `beam[][]` 두 배열이 읽기 쉽다.

### 오늘 외울 것

1. 방향 배열은 **4방향 반복문**에만. 정해진 칸은 `x - 1`, `y + 1`로 **직접** 쓴다.
2. 삭제·변경 검사 → **바꿔 보고, 전체 재검사, 안 되면 되돌리기**. 판정 함수는 하나.
3. 코드 전에 **제약 계산 1분**: 가장 단순한 방법이 시간 안에 되면 그걸로 간다.
4. 오답이면 **작은 예시 손 추적 10분**, 문제당 **상한 90분**.
