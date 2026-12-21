# 자물쇠와 열쇠 (Lv3, 2020 KAKAO BLIND)

## 문제

<https://school.programmers.co.kr/learn/courses/30/lessons/60059>

- M × M 열쇠(key)와 N × N 자물쇠(lock). 1은 돌기, 0은 홈.
- 열쇠는 회전(90도씩)과 이동이 가능하고, 자물쇠 영역 밖으로 나가도 된다.
- 자물쇠 영역 안에서: **홈은 전부 열쇠 돌기로 채워야** 하고, **돌기끼리 만나면 안 된다**.
- 열 수 있으면 true. 3 ≤ M ≤ N ≤ 20.

## 내 풀이 (2026-12-20, 정답)

- 걸린 시간: **2시간 35분**.
- 첫 설계: rotate 기반 완전탐색까지는 맞게 떠올렸다. 그런데 이걸 **큐 기반 탐색**으로 생각해서
  visited에 2차원 배열을 `String`으로 바꿔 넣는 구조를 만들었다.
  → 1시간쯤 지나서 "그냥 for문으로 다 돌리면 된다"는 걸 깨닫고 설계를 바꿨다.
- 가장 오래 걸린 곳: 열쇠가 자물쇠 바깥에 걸칠 때를 위해 **-1로 패딩하는 경계 인덱스**.
  머릿속으로만 계산하다 보니 식이 바로 안 떠올랐다.

```java
import java.util.*;

class Solution {

    private int[][] borderLock;
    int lockNum;
    int n;
    int m;

    private int[] dRotate = {0, 1, 2, 3};

    public boolean solution(int[][] key, int[][] lock) {
        this.m = key.length;
        this.n = lock.length;
        this.lockNum = 0;
        this.borderLock = new int[n + 2 * (m - 1)][n + 2 * (m - 1)];

        for (int i = 0; i < n + 2 * (m - 1); i++) {
            for (int j = 0; j < n + 2 * (m - 1); j++) {
                // ← 큰 배열 칸이 lock의 어디인지 "역으로" 계산. 여기서 시간을 제일 많이 썼다
                if (i - m + 1 >= 0 && j - m + 1 >= 0 && i - m + 1 < n && j - m + 1 < n) {
                    borderLock[i][j] = lock[i - m + 1][j - m + 1];
                    if (borderLock[i][j] == 0) lockNum++;
                    continue;
                }
                borderLock[i][j] = -1;
            }
        }

        for (int i = 0; i < n + 2 * (m - 1); i++) {
            for (int j = 0; j < n + 2 * (m - 1); j++) {
                for (int k = 0; k < dRotate.length; k++) {
                    int[][] rotateKey = rotateK(key, dRotate[k]);   // ← 위치마다 회전을 새로 계산
                    if (check(rotateKey, i, j)) {
                        return true;
                    }
                }
            }
        }

        return false;
    }

    private boolean check(int[][] key, int x, int y) {
        int keyNum = 0;
        for (int i = 0; i < m; i++) {
            for (int j = 0; j < m; j++) {
                // ← 시작점을 size 끝까지 돌아서 필요해진 범위 검사
                if (i + x >= n + 2 * (m - 1) || j + y >= n + 2 * (m - 1)) continue;
                if (borderLock[i + x][j + y] == -1) continue;
                if (borderLock[i + x][j + y] == 1 && key[i][j] == 1) return false;
                if (borderLock[i + x][j + y] == 0 && key[i][j] == 1) keyNum++;
            }
        }
        if (keyNum == lockNum) {
            return true;
        }
        return false;
    }

    private int[][] rotate(int[][] key) {
        int[][] rotateKey = new int[m][m];
        for (int i = 0; i < m; i++) {
            for (int j = 0; j < m; j++) {
                rotateKey[j][m - i - 1] = key[i][j];
            }
        }
        return rotateKey;
    }

    private int[][] rotateK(int[][] key, int k) {
        int[][] rotateKey = new int[m][m];
        for (int i = 0; i < m; i++) {
            for (int j = 0; j < m; j++) {
                rotateKey[i][j] = key[i][j];
            }
        }
        for (int i = 0; i < k; i++) {
            rotateKey = rotate(rotateKey);
        }
        return rotateKey;
    }
}
```

## 해답 (모범 답안)

핵심: **lock 칸을 기준으로 돌면 패딩이 필요 없다.**

- 열쇠의 이동량 `(dx, dy)`는 `-(m-1) ~ n-1`. 열쇠가 자물쇠에 한 칸이라도 걸치는 범위 전부다.
- lock의 각 칸 `(i, j)`에 겹치는 열쇠 칸은 `(i - dx, j - dy)`. 범위 밖이면 열쇠 값은 **0**으로 본다.
- 판정은 `lock + key == 1` 한 줄: 0이면 빈 홈, 2면 돌기 충돌, 1이면 정상이다.
- 시간: 회전 4 × 이동 39 × 39 × 칸 20 × 20 ≈ 240만 번 → 충분하다.

```java
class Solution {
    public boolean solution(int[][] key, int[][] lock) {
        int m = key.length, n = lock.length;
        for (int r = 0; r < 4; r++) {
            for (int dx = -(m - 1); dx < n; dx++)
                for (int dy = -(m - 1); dy < n; dy++)
                    if (fits(key, lock, dx, dy)) return true;
            key = rotate(key);   // 회전은 바깥 루프에서 한 번씩 누적
        }
        return false;
    }

    boolean fits(int[][] key, int[][] lock, int dx, int dy) {
        int m = key.length, n = lock.length;
        for (int i = 0; i < n; i++)
            for (int j = 0; j < n; j++) {
                int ki = i - dx, kj = j - dy;
                int k = (ki >= 0 && ki < m && kj >= 0 && kj < m) ? key[ki][kj] : 0;
                if (lock[i][j] + k != 1) return false;   // 0: 빈 홈, 2: 충돌
            }
        return true;
    }

    int[][] rotate(int[][] a) {   // 시계방향 90도
        int m = a.length;
        int[][] r = new int[m][m];
        for (int i = 0; i < m; i++)
            for (int j = 0; j < m; j++)
                r[j][m - 1 - i] = a[i][j];
        return r;
    }
}
```

- 예제 1(true)과 직접 만든 작은 케이스 3개(1×1 열쇠로 홈 1개 채우기 → true,
  홈 2개 → false, 홈 없는 자물쇠 → true)가 기대값과 같은 것을 확인했다.

### 패딩 방식을 쓸 거라면: "전부 채우고 가운데에 덮어쓰기"

```java
int off = m - 1;
int size = n + 2 * off;
int[][] board = new int[size][size];
for (int[] row : board) Arrays.fill(row, -1);   // 1) 전부 -1
for (int i = 0; i < n; i++)
    for (int j = 0; j < n; j++)
        board[i + off][j + off] = lock[i][j];   // 2) lock을 가운데에 정방향으로 복사

// 시작점은 0 ~ size - m 까지만 → check 안에 범위 검사가 필요 없다
for (int x = 0; x <= size - m; x++)
    for (int y = 0; y <= size - m; y++) ...
```

### 패딩을 할까, 말까?

이 문제는 **안 하는 쪽이 더 좋았다.** 패딩이 나쁜 기법이라서가 아니라 이 문제에 안 맞았다.

**이 문제에서 패딩이 손해였던 이유**

1. **바깥 칸에 따로 뜻이 없다.** 자물쇠 밖에 걸친 열쇠 칸은 무시하면 끝이다.
   "무시"를 표현하려고 -1이라는 세 번째 값을 만들고 그 경계를 계산하다가 시간을 가장 많이 썼다.
   안 하는 방식은 "범위 밖이면 0" 조건 하나로 끝난다.
2. **범위 검사가 한 곳뿐이다.** 패딩은 흩어진 범위 검사를 한 번에 없애려고 쓰는 기법이다.
   이 문제는 `fits` 안에서 한 번만 검사하면 되니 줄일 게 없다.
3. **패딩을 하고도 범위 검사가 남아 있었다.** 시작점을 `size` 끝까지 돌아서
   `check` 안에 `i + x >= size`가 여전히 필요했다. 경계 계산 비용과 범위 검사 비용을 둘 다 냈다.
   패딩을 쓰려면 시작점을 `0 ~ size - m`까지만 돌아서 범위 검사를 **완전히** 없애야 의미가 있다.

**패딩이 좋은 경우**

- **범위 검사가 여러 곳에서 반복될 때**: 격자 BFS나 시뮬레이션에서 4방향 이동마다 검사하는 경우.
  바깥을 벽으로 둘러 두면 "벽이면 멈춤" 하나로 처리된다.
- **바깥이 실제로 뜻을 가질 때**: "격자 밖으로 나가면 실패", "바깥은 바다"처럼 바깥이 하나의 상태일 때.
- **인덱스를 1부터 쓰는 게 편할 때**: 누적합 `prefix[i + 1]`, DP의 `dp[0]`처럼 한 칸 여유를 둘 때.

**판단 기준**

> 범위 검사가 **여러 곳**에 있거나 바깥이 **따로 뜻을 가지면** → 패딩한다.
> 검사가 **한 곳뿐**이고 바깥은 **무시하기만** 하면 되면 → 범위 밖을 0(없는 것)으로 보는 조건 하나로 끝낸다.

**시험장 관점**

- 둘 다 정답이 나온다. 중요한 건 **인덱스를 틀리지 않고 쓸 수 있느냐**다.
- 패딩 방식: `board[i + off][j + off] = lock[i][j]`처럼 **정방향 복사**로 조건을 없앤다.
- 안 하는 방식: `key[i - dx][j - dy]`에 **범위 조건 하나**만 붙인다.
- 안 하는 쪽이 개념이 하나 적어서(-1 없음, 패딩 크기 계산 없음) 실수할 곳도 적다.

## note (오답노트)

### 잘한 점

- 처음부터 "회전 × 위치 완전탐색"이라는 방향은 맞게 잡았다.
- 시계방향 회전 공식 `r[j][m-1-i] = a[i][j]`가 정확했다.
- `keyNum == lockNum` 판정이 정확했다. 빈 홈에 들어간 열쇠 돌기만 세니까
  홈이 하나라도 비면 숫자가 모자라서 걸러진다.
- 설계가 틀렸다는 걸 스스로 알아채고 갈아엎었다.

### 1. 경우를 다 셀 수 있으면 for문, BFS는 최단 거리용 → 1시간 손실

- 이 문제의 경우는 **(회전 4) × (x 이동) × (y 이동)** 이 전부다. 고정된 중첩 for로 다 돌 수 있다.
- 큐 + visited가 필요한 경우는 두 가지뿐이다.
  - **"최소 몇 번 만에"** 를 물을 때 (최단 거리 / 최소 횟수)
  - 다음 상태가 이전 상태에 따라 달라져서 **경우를 미리 셀 수 없을 때**
- visited에 `String` 키를 넣는 순간이 과하게 설계하고 있다는 신호였다.
- 개념: `Concepts/03-brute-force.md` 8. "위치 × 회전 전부 시도".

### 2. 패딩 인덱스는 역방향으로 계산하지 않는다 → 가장 큰 손실

```java
// X 큰 배열의 (i, j)가 lock의 어디인지 역으로 계산 + 조건 4개
if (i - m + 1 >= 0 && j - m + 1 >= 0 && i - m + 1 < n && j - m + 1 < n)
    borderLock[i][j] = lock[i - m + 1][j - m + 1];

// O 전부 -1로 채운 뒤, lock을 정방향으로 가운데에 덮어쓴다. 조건이 없다
board[i + off][j + off] = lock[i][j];
```

- 더 좋은 방법은 **기준을 lock 칸으로 바꿔서 패딩을 없애는 것**이다 (모범 답안).
  "범위 밖 열쇠 = 0"으로 처리하면 -1이라는 세 번째 값 자체가 필요 없다.

### 3. 반복되는 인덱스 식은 변수로 만든다

- `n + 2 * (m - 1)`이 코드에 5번 나온다. 읽을 때마다 머릿속에서 다시 계산해야 한다.
- `int off = m - 1; int size = n + 2 * off;`처럼 이름을 붙이면 식이 짧아지고 실수도 줄어든다.

### 4. 인덱스가 헷갈리면 종이에 표를 그린다

- "종이에 적었으면 금방 생각했으려나" → 그렇다.
- n = 3, m = 3 정도로 작게 잡고 큰 배열 칸 번호와 lock 칸 번호를 나란히 적으면
  `off = m - 1`이 바로 보인다. 5분 투자로 30분을 아낀다.

### 5. 변하지 않는 계산은 루프 밖으로

- `rotateK(key, k)`를 `(i, j)` 위치마다 새로 호출했다. 같은 회전 결과를 수천 번 다시 만든다.
- 회전 루프를 가장 바깥에 두고 끝에서 `key = rotate(key)`로 누적하면 회전은 총 4번이다.
- 이번에는 제약이 작아서 통과했지만, 습관으로 고칠 부분이다.

### 6. 작은 것들

- `dRotate = {0, 1, 2, 3}` → 필요 없다. `for (int r = 0; r < 4; r++)`.
- `rotateK`의 복사 루프 → `rotate`가 이미 새 배열을 반환하므로 필요 없다.
- `if (조건) return true; return false;` → `return 조건;` (기둥과 보에 이어 두 번째)
- 시작점을 `size` 끝까지 돌지 말고 `size - m`까지만 돌면 `check` 안의 범위 검사가 사라진다.

### 오늘 외울 것

1. **최소 횟수를 묻지 않고 경우를 셀 수 있으면 for문**으로 완전탐색한다. BFS는 최단 거리용.
2. 패딩은 **범위 검사가 여러 곳이거나 바깥에 뜻이 있을 때만** 한다. 할 거면 **전부 채우고 가운데에 정방향으로 덮어쓴다**.
   검사가 한 곳뿐이면 **범위 밖 = 0** 조건 하나로 끝낸다.
3. 반복되는 인덱스 식은 **`off`, `size` 변수로**.
4. 인덱스가 헷갈리면 **작은 예시로 종이에 표**를 그린다.
5. **변하지 않는 계산(회전 등)은 루프 밖으로** 뺀다.
