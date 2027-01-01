# Codility NumberOfDiscIntersections (Lesson 6, 정렬)

## 문제

<https://app.codility.com/programmers/lessons/6-sorting/number_of_disc_intersections/>

- 원 N개가 한 직선 위에 있다. 원 `i`의 중심은 `i`, 반지름은 `A[i]`.
- 만나는 원의 쌍이 몇 개인지 구한다. 끝이 닿기만 해도 만난 것이다.
- 10,000,000쌍을 넘으면 `-1`. N ≤ 100,000, `A[i]` ≤ 2,147,483,647.

## 내 풀이 (2027-01-01, 정답, 힌트 사용, 1회 오답 후)

- 걸린 시간: 약 **1시간 30분** (상한 40분). 40분 동안 접근을 못 찾아 힌트를 봤다(원을 선분으로 바꾸기, 왼쪽부터 훑기).
- 처음에는 O(N²)으로 제출해 틀렸고, 이분탐색으로 바꿔 맞았다.
- 시간: O(N log N).

```java
import java.util.*;

class Solution {
    public int solution(int[] A) {
        int answer = 0;
        List<long[]> line = new ArrayList<long[]>();
        for (int i = 0; i < A.length; i++) {
            line.add(new long[] {(long)i - A[i], (long)i + A[i]});
        }

        line.sort((a, b) -> {
            if (a[0] == b[0]) {
                return Long.compare(a[1], b[1]);
            }
            return Long.compare(a[0], b[0]);
        });

        for (int i = 0; i < line.size(); i++) {
            int hi = biSearch(i, line.get(i)[1], line);
            answer = hi - i - 1 + answer;
            if (answer > 10000000) {
                return -1;
            }
        }

        return answer;
    }

    private int biSearch(int i, long end, List<long[]> line) {
        int lo = i;
        int hi = line.size();
        while (lo + 1 < hi) {
            int mid = lo + (hi - lo) / 2;
            if (line.get(mid)[0] <= end) lo = mid;
            else hi = mid;
        }
        return hi;
    }
}
```

## 다른 풀이 (시작점과 끝점을 따로 정렬)

핵심: **선분이 열리는 순간, 지금 열려 있는 선분 수만큼 새 쌍이 생긴다.**

```java
import java.util.*;

class Solution {
    public int solution(int[] A) {
        int n = A.length;
        long[] start = new long[n];
        long[] end = new long[n];
        for (int i = 0; i < n; i++) {
            start[i] = (long) i - A[i];
            end[i] = (long) i + A[i];
        }
        Arrays.sort(start);
        Arrays.sort(end);

        int pairs = 0;
        int closed = 0;                                  // 이미 닫힌 선분 수
        for (int i = 0; i < n; i++) {
            while (end[closed] < start[i]) closed++;     // 같으면 닿은 것이므로 닫지 않는다
            pairs += i - closed;                         // 앞서 열린 i개 중 아직 열려 있는 수
            if (pairs > 10_000_000) return -1;
        }
        return pairs;
    }
}
```

## note (오답노트)

### 잘한 점

- 시작점으로 정렬하고, 선분마다 "내 끝점 이전에 시작하는 선분 수"를 이분탐색으로 셌다. 각 쌍을 앞 선분에서 한 번만 세므로 중복이 없다.
- `(long)i + A[i]`로 더하기 **전에** `long`으로 바꿨다.

### 1. 이분탐색의 시작값: `lo = i`가 맞고 `lo = i + 1`은 틀리다

`lo + 1 < hi` 방식의 약속: **`lo`는 항상 조건을 만족, `hi`는 항상 불만족.** (이 문제는 만족하는 쪽이 왼쪽)

- `lo = i`: 내 시작점 ≤ 내 끝점이므로 **항상 만족**한다.
- `lo = i + 1`: 다음 선분이 안 겹칠 수 있어 약속이 깨진다.

```
A = [0, 0]  →  선분 [0, 0], [1, 1]   정답 0
lo = i + 1이면 i = 0에서 hi = 2 → 2 - 0 - 1 = 1쌍 (틀림)
```

### 2. N을 먼저 본다

N = 100,000이면 O(N²)은 최대 100억 번이라 안 된다. 코드를 쓰기 전에 O(N log N) 이하로 정한다.

### 3. `long` 정렬 문법

비교자는 `int`를 반환해야 한다. `long`끼리 뺀 값을 그대로 반환하면 컴파일 에러가 난다.

```java
line.sort((a, b) -> a[0] - b[0]);                          // X long을 int로 반환할 수 없음
line.sort((a, b) -> Long.compare(a[0], b[0]));             // O
line.sort(Comparator.comparingLong(a -> a[0]));            // O
```

### 오늘 외울 것

1. 직선 위의 원, 시간표, 예약 → **선분(구간)으로 바꾸고 정렬**한다.
2. 이분탐색의 `lo`, `hi` 초깃값은 **약속을 항상 지키는 값**으로 정한다.
3. `long` 비교는 **`Long.compare`**.
