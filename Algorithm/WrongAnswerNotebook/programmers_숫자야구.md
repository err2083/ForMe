# 숫자 야구

## 문제

<https://school.programmers.co.kr/learn/courses/30/lessons/451808>

- 비밀번호는 **1 ~ 9 서로 다른 숫자 4개**. `submit(수)`를 부르면 `"xS yB"` 단서를 준다.
- `submit`을 **n번 이하**로 부르고 비밀번호를 반환한다. 제출할 수 있는 수는 1000 ~ 9999.
- 제출하는 수에는 **0이나 중복 숫자가 있어도 된다.** 예: 비밀번호 1357에 3333을 내면 `1S 3B`.
- 일부 테스트는 `submit`을 부를 때마다 비밀번호가 바뀐다(이전 단서와 모순되지 않게). **운으로 통과할 수 없고 최악의 경우까지 n번 안에** 끝나야 한다.

| 그룹 | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| n | 3024 | 33 | 14 | 9 | **6** |
| 배점 | 10% | 40% | 25% | 15% | 10% |

## 내 풀이 (정답)

핵심: 가능한 비밀번호 3,024개를 모두 넣어 두고, 단서와 맞지 않는 후보를 지운다.

```java
import java.util.LinkedList;
import java.util.Queue;
import java.util.function.Function;

class Solution {
    public int solution(int n, Function<Integer, String> submit) {
        Queue<Integer> queue = cases();
        int[] quick = {1123, 6445, 7798};
        int i = 0;
        Integer poll;
        while (queue.size() > 1) {
            if (i < 3) {
                poll = quick[i];
                i++;
            } else {
                poll = queue.poll();
            }
            String apply = submit.apply(poll);

            if (apply.equals("4S 0B")) return poll;
            removeCases(queue, poll, apply);
        }

        return queue.poll();
    }

    private void removeCases(Queue<Integer> queue, int expected, String apply) {
        int size = queue.size();
        for (int i = 0; i < size; i++) {
            Integer poll = queue.poll();
            if (checkApply(expected, poll, apply)) {
                queue.add(poll);
            }
        }
    }

    private boolean checkApply(int expected, int actual, String apply) {
        int[] actualArray = convertArray(actual);
        int[] expectedArray = convertArray(expected);

        int strike = 0;
        int ball = 0;

        for (int i = 0; i < actualArray.length; i++) {
            if (actualArray[i] == expectedArray[i]) {
                strike++;
            }

            for (int j = 0; j < expectedArray.length; j++) {
                if (i == j) continue;
                if (actualArray[i] == expectedArray[j]) {
                    ball++;
                }
            }
        }

        StringBuilder sb = new StringBuilder().append(strike).append("S").append(" ").append(ball).append("B");
        return apply.equals(sb.toString());
    }

    private int[] convertArray(int number) {
        int[] array = new int[4];
        int temp = number;
        for (int i = 3; i >= 0; i--) {
            array[i] = temp % 10;
            temp = temp / 10;
        }
        return array;
    }

    private Queue<Integer> cases() {
        Queue<Integer> queue = new LinkedList<>();
        for (int i = 1234; i <= 9876; i++) {
            // 자리수에 동일한 숫자가 있다거나
            // 0이 있다거나
            if (sameDigit(i)) {
                continue;
            }

            if (Integer.toString(i).contains("0")) {
                continue;
            }
            queue.add(i);
        }
        return queue;
    }

    private boolean sameDigit(int n) {
        boolean[] digits = new boolean[10];
        while (n > 0) {
            int digit = n % 10;
            if (digits[digit]) {
                return true;
            }
            digits[digit] = true;
            n /= 10;
        }
        return false;
    }
}
```

## 해답 (모범 답안): 같은 방법, 짧은 구현

1. 후보를 모두 만든다. 9 × 8 × 7 × 6 = **3,024개**.
2. 하나를 제출하고 단서를 받는다.
3. 후보마다 "이게 비밀번호였다면 같은 단서가 나왔을까?"를 계산해서, 다르면 지운다.
4. 후보가 1개 남으면 그게 답이다. **다시 제출하지 않고 바로 반환**한다.

```java
import java.util.*;
import java.util.function.Function;

class Solution {
    public int solution(int n, Function<Integer, String> submit) {
        int[] quick = {1123, 6445, 7798};
        List<Integer> cand = cases();

        for (int turn = 0; cand.size() > 1; turn++) {
            int guess = turn < quick.length ? quick[turn] : cand.get(0);
            String result = submit.apply(guess);
            cand.removeIf(c -> !judge(guess, c).equals(result));
        }
        return cand.get(0);
    }

    // guess를 냈을 때 비밀번호가 secret이면 나올 단서
    String judge(int guess, int secret) {
        String g = String.valueOf(guess), s = String.valueOf(secret);
        int strike = 0, ball = 0;
        for (int i = 0; i < 4; i++) {
            if (g.charAt(i) == s.charAt(i)) strike++;
            else if (s.indexOf(g.charAt(i)) >= 0) ball++;
        }
        return strike + "S " + ball + "B";
    }

    // 1 ~ 9 서로 다른 숫자 4개: 9 * 8 * 7 * 6 = 3,024개
    List<Integer> cases() {
        List<Integer> list = new ArrayList<>();
        for (int i = 1; i < 10; i++)
            for (int j = 1; j < 10; j++)
                for (int k = 1; k < 10; k++)
                    for (int l = 1; l < 10; l++)
                        if (i != j && i != k && i != l && j != k && j != l && k != l)
                            list.add(1000 * i + 100 * j + 10 * k + l);
        return list;
    }
}
```

내 풀이와 달라진 곳은 구현뿐이다.

| | 내 풀이 | 모범 답안 |
|---|---|---|
| 후보 지우기 | 큐에서 꺼내고 다시 넣기 | `removeIf` 한 줄 |
| 숫자 비교 | `int[]`로 바꿔 2중 for문 | `String`의 `charAt`, `indexOf` |
| 후보 만들기 | 1234 ~ 9876에서 0과 중복 거르기 | 4중 for문 |

비밀번호 3,024개에 모두 돌려서 제출 횟수를 세어 봤다.

| 풀이 | 최악 | 평균 | n = 6 |
|---|---|---|---|
| 내 풀이 (`quick` 3개) | **6번** | 4.57 | 통과 |
| 모범 답안 | **6번** | 4.57 | 통과 |
| `quick` 없이 남은 후보를 앞에서부터 제출 | 7번 (12개) | 4.62 | **실패** |
| 처음에 틀린 코드 (`i < queue.size()`) | 14번 | 11.54 | **실패** |

## note (오답노트)

### 잘한 점

- "정답을 찾는다"가 아니라 **"불가능한 후보를 지운다"** 로 접근했다. 이 문제의 핵심이다.
- 후보가 1개 남으면 제출하지 않고 반환했다. `submit` 한 번을 아낀다.
- `quick`으로 첫 세 수를 고정했다. 이게 없으면 마지막 그룹(n = 6)에서 틀린다.

### 1. 크기가 변하는 컬렉션의 `size()`를 for문 조건에 쓰지 않는다 (틀린 원인)

```java
// X: 후보를 지울 때마다 size()가 줄어서 끝까지 못 돈다
for (int i = 0; i < queue.size(); i++) { ... }

// O: 시작할 때 크기를 저장한다
int size = queue.size();
for (int i = 0; i < size; i++) { ... }
```

- 처음에는 "다시 넣어서 size가 늘어난다"고 이해했는데, 실제로는 반대다. 꺼내고 다시 넣으면 size는 그대로고, **안 넣을 때(지울 때) 줄어든다.**
- 예: 후보 `[A, B, C, D]`에서 A, B, C, D를 모두 지워야 할 때

| i | 꺼낸 것 | 남은 size | 다음 조건 |
|---|---|---|---|
| 0 | A 지움 | 3 | 1 < 3 → 계속 |
| 1 | B 지움 | 2 | 2 < 2 → **끝** |

- C, D는 검사도 못 받고 남는다. **지운 개수만큼 검사를 빼먹는다.**
- 진짜 비밀번호는 지워지지 않으니 답은 맞게 나온다. 하지만 후보가 덜 줄어서 제출이 최대 14번까지 늘고, n = 9와 n = 6에서 틀린다.
- **답은 맞는데 횟수 초과**라면 후보를 제대로 지우고 있는지부터 본다.
- BFS에서 한 층씩 처리할 때도 똑같이 `int size = queue.size();`를 먼저 저장한다.

### 2. 첫 수로 `1123`을 내는 게 왜 좋은가

- 좋은 제출은 후보를 **고르게 나누는** 제출이다. 맞히는 게 목적이 아니다.
- 단서를 받은 뒤 **최악의 경우 남는 후보 수**를 비교하면 보인다.

| 제출 | 최악의 경우 남는 후보 |
|---|---|
| 1234 | 840개 |
| 1123 | 720개 |
| 1123, 6445 | 162개 |
| 1123, 6445, 7798 | **48개** |

- `1123`은 비밀번호가 될 수 없지만 정보를 더 많이 준다. **제출하는 수가 꼭 후보일 필요는 없다.**
- 외운 숫자 없이 풀려면: 매번 1 ~ 9 서로 다른 숫자 4개짜리 수를 모두 시험해 보고, 최악의 경우 남는 후보가 **가장 적은 수**를 제출한다(미니맥스). 이 방법도 최악 6번이었다. 다만 계산이 훨씬 많다.

### 3. 중복 숫자를 제출하면 판정 방향이 중요하다

- 단서는 **제출한 수의 각 자리**를 기준으로 센다. 두 수의 자리를 바꾸면 결과가 다르다.

```java
judge(3333, 1357)   // 1S 3B  ← 제출 3333, 비밀번호 1357
judge(1357, 3333)   // 1S 0B  ← 순서를 바꾸면 틀린다
```

- 둘 다 중복이 없으면 바꿔도 같아서 실수가 안 보인다. `1123`을 쓰는 순간 드러난다.
- 매개변수 이름을 `expected`, `actual`보다 `guess`, `secret`으로 지으면 헷갈리지 않는다.

### 4. 구현을 줄이는 방법

- 자릿수를 비교할 때는 `String`으로 바꾸면 `convertArray`가 필요 없다.
- strike면 끝, 아니면 `indexOf`로 ball을 확인한다. `else if`라서 `i == j` 검사도 필요 없다.
- 조건에 맞는 것만 남길 때는 `list.removeIf(조건)`. 1번의 size 실수가 생길 자리가 없다.
- 람다 안에서 쓰는 변수는 값을 다시 넣지 않아야 한다. 그래서 `guess`와 `result`를 반복문 안에서 새로 선언했다.

### 5. 큐 생성

```java
import java.util.LinkedList;
import java.util.Queue;

Queue<Integer> queue = new LinkedList<>();
```

### 오늘 외울 것

1. 단서로 답을 맞히는 문제는 **모든 후보를 만들고, 단서와 안 맞는 후보를 지운다.**
2. 도는 동안 크기가 변하면 `int size = queue.size();`를 **먼저 저장**한다. 리스트라면 `removeIf`.
3. 횟수 제한이 빡빡하면 정답일 것 같은 수보다 **후보를 고르게 나누는 수**를 낸다.
4. 판정 함수는 **제출한 수가 기준**이다. 매개변수 순서를 지킨다.
