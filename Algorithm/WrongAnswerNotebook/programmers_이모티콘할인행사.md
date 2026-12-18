# 이모티콘 할인행사 (Lv2)

## 문제

<https://school.programmers.co.kr/learn/courses/30/lessons/150368>

- 이모티콘마다 할인율 10 / 20 / 30 / 40% 중 하나를 정한다.
- 사용자 `[비율, 가격]`: 할인율이 **비율 이상**인 이모티콘은 모두 산다.
- 산 금액 합이 **가격 이상**이면 구매를 모두 취소하고 이모티콘 플러스에 가입한다.
- 목표: 1순위 가입자 수 최대, 2순위 판매액 최대. `[가입자 수, 판매액]` 반환.
- 사용자 ≤ 100, 이모티콘 ≤ 7, 가격은 100의 배수.

## 내 풀이 (2026-12-18, 12/17 문제, 정답)

```java
import java.util.*;

class Solution {

    int[] discount = {40, 30, 20, 10};

    public int[] solution(int[][] users, int[] emoticons) {
        int[] answer = new int[2];

        // [[이모티콘 플러스 유무, 총 가격]]

        int fCase = (int) Math.pow(discount.length, emoticons.length);
        // 2 ^ 14 = 2^10 + 2*4 = 1024 * 16
        for (int i = 0; i < fCase; i++) {
            String f = Integer.toString(i, 4);
            String padding = "0".repeat(Math.max(0, emoticons.length - f.length())) + f;

            char[] ca = padding.toCharArray();
            int[][] result = new int[users.length][2];
            for (int j = 0; j < users.length; j++) {
                for (int e = 0; e < emoticons.length; e++) {
                    int discountEmotion = (emoticons[e] / 100) * discount[ca[e] - '0'];
                    if (users[j][0] <= discount[ca[e] - '0'] && result[j][0] == 0) {
                        result[j][1] = result[j][1] + emoticons[e] - discountEmotion;
                        if (result[j][1] >= users[j][1]) {
                            result[j][1] = 0;
                            result[j][0] = 1;
                        }
                    }
                }
            }
            answer = max(answer, result);
        }
        return answer;
    }

    private int[] max(int[] answer, int[][] result) {
        int ep = 0;
        int money = 0;
        for (int i = 0; i < result.length; i++) {
            if (result[i][0] == 1) {
                ep += result[i][0];
            } else {
                money += result[i][1];
            }
        }
        int[] ret = new int[]{ep, money};

        if (answer[0] < ep) {
            return ret;
        } else if (answer[0] == ep && answer[1] < money) {
            return ret;
        }

        return answer;
    }
}
```

## 해답 (모범 답안)

핵심: **이모티콘마다 할인율 4개 중 하나 고르기 = 중복순열 (4^7 = 16,384가지)**.
경우마다 사용자 100명 × 이모티콘 7개를 계산해도 약 1,100만 번 → 충분히 빠르다.
(개념: `Concepts/03-brute-force.md` 4-4 중복순열)

```java
class Solution {
    int[] rates = {10, 20, 30, 40};
    int[] best = new int[2];

    public int[] solution(int[][] users, int[] emoticons) {
        dfs(0, new int[emoticons.length], users, emoticons);
        return best;
    }

    void dfs(int depth, int[] chosen, int[][] users, int[] emoticons) {
        if (depth == emoticons.length) {
            evaluate(chosen, users, emoticons);
            return;
        }
        for (int r : rates) {
            chosen[depth] = r;
            dfs(depth + 1, chosen, users, emoticons);
        }
    }

    void evaluate(int[] chosen, int[][] users, int[] emoticons) {
        int plus = 0, sales = 0;
        for (int[] u : users) {
            int sum = 0;
            for (int e = 0; e < emoticons.length; e++) {
                if (chosen[e] >= u[0]) sum += emoticons[e] * (100 - chosen[e]) / 100;
            }
            if (sum >= u[1]) plus++;
            else sales += sum;
        }
        if (plus > best[0] || (plus == best[0] && sales > best[1])) {
            best = new int[]{plus, sales};
        }
    }
}
```

- 예제 1 → `[1, 5400]`, 예제 2 → `[4, 13860]` 확인.

## note (오답노트)

### 잘한 점

- 이 문제가 **완전탐색**이라는 걸 바로 알았고, 4^7 × 100 × 7로 시간 안에 된다는 것도 계산했다.
- "비율 **이상** 할인이면 산다"를 `rate <= discount`로 경계까지 맞게 옮겼다.
- 결과 비교 순서(가입자 수 먼저, 같으면 판매액)가 정확하다.
- 4진수 숫자 하나로 모든 할인 조합을 나타낸 건 좋은 발상이다.

### 1. 할인가는 곱하기 먼저, 나누기 나중

```java
(emoticons[e] / 100) * d        // △ 가격이 100의 배수라서 우연히 맞음
emoticons[e] * (100 - d) / 100  // O 항상 맞음
```

- 가격이 1250이면 `1250 / 100 = 12`로 소수점이 잘려 값이 틀린다.
- 정수로 비율을 계산할 때는 **곱하기를 먼저, 나누기를 나중에** 한다.
- `07-common-mistakes.md` 12-1에 정리했다.

### 2. 4진수 문자열 변환은 실수할 곳이 많다 → 중복순열은 DFS

- `Integer.toString(i, 4)` → 0 채우기 → `toCharArray()` → `ca[e] - '0'`
  → 실수할 수 있는 곳이 네 군데.
- 숫자 방식을 쓰려면 문자열 없이 `%`, `/`로 자리수를 꺼낸다.

```java
int code = i;
for (int e = 0; e < n; e++) {
    chosen[e] = rates[code % 4];
    code /= 4;
}
```

- 그래도 시험에서는 **"대상마다 옵션 중 하나 고르기 = 중복순열 = DFS"**로 외워 둔다.
  옵션 수나 대상 수가 바뀌어도 같은 틀로 짤 수 있다.

### 3. 값이 쌓이기만 하면 끝까지 더한 뒤 한 번만 판단

- 지금은 `result[j] = [가입 여부, 금액]`에 저장하고, 기준을 넘는 순간 금액을 0으로 바꾸고 가입 표시를 한다.
- 금액은 더해지기만 하고 줄지 않으므로 **끝까지 다 더한 뒤 한 번만 판단**해도 결과가 같다.

```java
int sum = 0;
for (...) if (d >= rate) sum += ...;
if (sum >= limit) plus++; else sales += sum;
```

- 그러면 2차원 배열, 가입 표시, `max()` 안의 다시 세는 반복문이 모두 필요 없다.

### 4. 작은 것들

- `ep += result[i][0]` → `ep++`가 의도를 더 잘 보여준다.
- `max()` → `better()` / `update()`처럼 뭘 하는 함수인지 드러나는 이름으로.
- 주석 `2^10 + 2*4`는 틀렸다. 맞는 건 `2^10 * 2^4`. 시험 중 주석 계산이 틀리면 판단도 꼬인다.

### 오늘 외울 것

1. 대상마다 옵션 하나 고르기 → **중복순열 DFS** (경우 수 = 옵션 수^대상 수)
2. 정수 비율 계산은 **곱하기 먼저, 나누기 나중**: `price * (100 - d) / 100`
3. 값이 쌓이기만 하면 **끝까지 더한 뒤 한 번만 판단**한다. 중간 상태를 저장하지 않는다.
4. 최댓값 갱신 조건: `a > best[0] || (a == best[0] && b > best[1])`
