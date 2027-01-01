# 보석 쇼핑 (Lv3)

## 문제

<https://school.programmers.co.kr/learn/courses/30/lessons/67258>

- 진열대에 보석이 한 줄로 있다. **모든 종류를 하나 이상 포함하는 가장 짧은 연속 구간**을 구한다.
- 길이가 같으면 **시작 번호가 가장 작은** 구간. 번호는 1부터.
- 진열대 길이 ≤ 100,000.

## 내 풀이 (2027-01-01, 정답)

- 걸린 시간: 약 **60분** (상한 60분). 이 유형은 처음이었다.
- 시간: O(N). `lo`와 `hi`가 각각 최대 N번만 움직인다.

```java
import java.util.*;

class Solution {
    public int[] solution(String[] gems) {

        Set<String> set = new HashSet<>();

        for(int i = 0; i < gems.length; i++) {
            set.add(gems[i]);
        }

        Map<String, Integer> map = new HashMap<String, Integer>();
        int lo = 0;
        int[] answer = new int[]{0, gems.length - 1};
        for (int hi = 0; hi < gems.length; hi++) {
            map.merge(gems[hi], 1, (a, b) -> a + b);
            while (map.size() >= set.size()) {
                if (hi - lo < answer[1] - answer[0]) {
                    answer = new int[] {lo, hi};
                }
                String gem = gems[lo++];
                if (map.merge(gem, -1, (a, b) -> a + b) == 0) {
                    map.remove(gem);
                }
            }
        }

        return new int[] {answer[0] + 1, answer[1] + 1};
    }
}
```

로직은 고칠 곳이 없다. 짧게 줄일 수 있는 부분만 적는다.

```java
int kinds = new HashSet<>(Arrays.asList(gems)).size();   // 종류 수 한 줄
map.merge(gems[hi], 1, Integer::sum);                    // (a, b) -> a + b 대신
```

## note (오답노트)

### 잘한 점

- 개수가 0이 된 키를 지웠다. 그래서 `map.size()`가 종류 수와 같다.
- `<`로 비교해 길이가 같으면 먼저 찾은 구간(시작 번호가 작은 구간)이 남는다. `<=`면 틀린다.
- 답의 초깃값을 전체 구간으로 두었다. 전체는 항상 조건을 만족하므로 안전하다.

### 1. 템플릿: 바뀌는 것은 세 가지뿐이다

```java
int lo = 0;
for (int hi = 0; hi < n; hi++) {
    // ① a[hi] 넣기
    while (/* ② 조건 */) {
        // ③ 답 갱신 (최소일 때)
        // a[lo++] 빼기
    }
    // ③ 답 갱신 (최대일 때)
}
```

| 찾는 것 | while 조건 | 답 갱신 위치 |
|---|---|---|
| 조건을 만족하는 **가장 짧은** 구간 | 만족하는 동안 | while **안**, 빼기 **전** |
| 조건을 만족하는 **가장 긴** 구간 | 어기는 동안 | while **뒤** |

### 2. 템플릿을 써도 되는지 확인한다

**구간을 늘리면 조건에 가까워지기만 하고, 줄이면 멀어지기만 해야 한다.**

- 종류 수, 양수의 합: 된다.
- 음수가 섞인 합: 안 된다 → 누적합 + 해시.

### 오늘 외울 것

1. "연속 구간" + "가장 짧은/긴" → **슬라이딩 윈도우**부터 생각한다.
2. **최소는 while 안, 최대는 while 뒤**에서 갱신한다.
3. 종류 수를 셀 때는 개수가 0이면 **`remove`**.
