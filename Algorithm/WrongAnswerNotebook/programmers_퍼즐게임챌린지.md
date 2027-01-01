# 퍼즐 게임 챌린지 (Lv2)

## 문제

<https://school.programmers.co.kr/learn/courses/30/lessons/340212>

- 퍼즐 i의 난이도 `diffs[i]`, 걸리는 시간 `times[i]`. 내 숙련도는 `level`.
- `diffs[i] <= level`이면 `times[i]`만 걸린다.
- `diffs[i] > level`이면 `diffs[i] - level`번 틀린다. 틀릴 때마다 `times[i] + times[i-1]`이 걸리고, 마지막에 `times[i]`로 푼다.
- 전체 시간이 `limit` 이하가 되는 `level`의 **최솟값**(1 이상의 정수)을 구한다.
- 퍼즐 ≤ 300,000, 난이도 ≤ 100,000, 시간 ≤ 10,000, `limit` ≤ 10^15. `diffs[0] = 1`.

## 내 풀이 (2027-01-01, 정답, 1회 오답 후)

- 걸린 시간: 약 **30분** (상한 60분).
- 첫 제출은 **정답이 1인 경우**의 경계를 생각하지 못해 틀렸다. 아래는 고친 코드다.

```java
class Solution {

    // 단조성: 내 레벨이 커질수록 시간은 적게 걸림
    // 1  2  3  4  5  6
    // 50 40 30 20 10 6
    public int solution(int[] diffs, int[] times, long limit) {
        return biseach(diffs, times, limit);
    }

    private int biseach(int[] diffs, int[] times, long limit) {
        int lo = 0;
        int hi = 100001;
        while (lo + 1 < hi) {
            int mid = lo + (hi - lo) / 2;
            if (!check(diffs, times, limit, mid)) {
                lo = mid;
            }
            else {
                hi = mid;
            }
        }

        return hi;
    }

    private boolean check(int[] diffs, int[] times, long limit, int level) {
        long l = 0;
        for (int i = 0; i < diffs.length; i++) {
            if (level >= diffs[i]) l += times[i];
            else {
                int loop = diffs[i] - level;                     // ← long이어야 한다
                l += (times[i - 1] + times[i]) * loop + times[i];
            }
        }
        return l <= limit;
    }
}
```

## 해답 (고친 버전)

핵심: **레벨이 오르면 시간은 늘지 않는다 → `limit` 이하가 되는 첫 레벨을 이분탐색(파라메트릭 서치)으로 찾는다.**
시간: 300,000 × 약 17번 ≈ 500만 번.
(개념: `Concepts/04-binary-search.md` 6, 7장)

```java
class Solution {
    public int solution(int[] diffs, int[] times, long limit) {
        int lo = 0;         // 항상 실패하는 값 (가능한 최솟값 1 - 1)
        int hi = 100000;    // 항상 성공하는 값 (최대 난이도)
        while (lo + 1 < hi) {
            int mid = lo + (hi - lo) / 2;
            if (check(diffs, times, limit, mid)) hi = mid;
            else lo = mid;
        }
        return hi;
    }

    private boolean check(int[] diffs, int[] times, long limit, int level) {
        long total = 0;
        for (int i = 0; i < diffs.length; i++) {
            long loop = Math.max(0, diffs[i] - level);
            if (loop > 0) total += (times[i - 1] + times[i]) * loop;   // diffs[0] = 1이라 i = 0은 안 들어온다
            total += times[i];
        }
        return total <= limit;
    }
}
```

## note (오답노트)

### 잘한 점

- 코드를 쓰기 전에 단조성을 작은 표로 적어 확인했다.
- 판정(`check`)과 탐색을 나눴다.
- `i - 1` 접근은 문제의 `diffs[0] = 1` 조건을 보고 안전하다고 판단했다.

### 1. 정답이 1인 경우: `lo`와 `hi`의 뜻부터 정한다

`while (lo + 1 < hi)` 방식은 아래 약속이 있어야 맞다.

- `lo` = **항상 실패하는 값** → 답의 최솟값보다 하나 작게: `1 - 1 = 0`
- `hi` = **항상 성공하는 값** → 최대 난이도 `100000`

`lo`는 절대 답이 되지 않는다. `lo = 1`로 시작하면 정답 1이 나올 수 없다.

제출 전에 답이 양 끝인 입력을 직접 넣어 본다.

| 확인할 것 | 입력 | 답 |
|---|---|---|
| 답이 최솟값 | `diffs=[1], times=[1], limit=1` | 1 |
| 답이 최댓값 | `diffs=[1, 100000], times=[1, 1], limit=2` | 100000 |

### 2. 결과를 `long`에 담아도 곱셈은 `int`로 계산된다

```java
int loop = diffs[i] - level;
l += (times[i - 1] + times[i]) * loop + times[i];   // △ 오른쪽을 int로 다 계산한 뒤 long에 더함

long loop = diffs[i] - level;
l += (times[i - 1] + times[i]) * loop + times[i];   // O 곱셈부터 long
```

- 이번 최댓값은 20,000 × 99,999 + 10,000 = 1,999,990,000. `int` 한계 2,147,483,647을 **겨우** 넘지 않아 우연히 맞았다.
- 곱셈이 나오면 피연산자 하나를 `long`으로 둔다.

### 오늘 외울 것

1. `lo + 1 < hi` 이분탐색: **`lo`는 항상 실패, `hi`는 항상 성공**. 최솟값을 찾으면 `hi`를 반환한다.
2. 제출 전에 **답이 최솟값인 입력과 최댓값인 입력**을 직접 넣는다.
3. 곱셈은 **곱하기 전에 `long`**으로 만든다. 받는 변수만 `long`이면 늦다.
