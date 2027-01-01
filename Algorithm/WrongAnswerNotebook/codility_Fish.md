# Codility Fish (Lesson 7, 스택)

## 문제

<https://app.codility.com/programmers/lessons/7-stacks_and_queues/fish/>

- 물고기 N마리가 강을 따라 한 줄로 있다. `A[i]`는 크기(모두 다름), `B[i]`는 방향(0은 상류 ←, 1은 하류 →).
- 마주 보고 만나면 큰 물고기가 작은 물고기를 먹는다. 속도는 모두 같다.
- 살아남는 물고기 수를 구한다. N ≤ 100,000.

## 내 풀이 (2027-01-01, 100%, 1회 오답 후)

- 걸린 시간: 첫 제출 20분(37%) + 다시 풀기 약 30분. 합쳐서 **50분~1시간** (상한 30분).
- 시간: O(N). 물고기마다 스택에서 완전히 빠지는 것은 한 번뿐이다.

```java
import java.util.*;

class Solution {
    public int solution(int[] A, int[] B) {
        Deque<Integer> stack = new ArrayDeque<Integer>();
        for (int i = 0; i < A.length; i++) {
            if (stack.isEmpty()) stack.push(i);
            else {
                while (!stack.isEmpty()) {
                    int top = stack.pop();
                    if (B[top] == 0 || (B[top]) == 1 && B[i] == 1) {
                        stack.push(top);
                        stack.push(i);
                        break;
                    }

                    if (A[top] > A[i]) {
                        stack.push(top);
                        break;
                    }

                    if (A[top] < A[i]) {
                        if (stack.isEmpty()) {
                            stack.push(i);
                            break;
                        }
                        continue;
                    }
                    break;
                }
            }
        }

        return stack.size();
    }
}
```

## 해답 (짧게 정리한 버전)

핵심: **스택에는 아직 싸울 수 있는 →만 넣는다.** ←가 오면 질 때까지 싸우고, 스택을 다 비우면 살아남는다.

```java
import java.util.*;

class Solution {
    public int solution(int[] A, int[] B) {
        Deque<Integer> right = new ArrayDeque<>();   // 살아 있는 → 물고기의 크기
        int leftAlive = 0;                           // 끝까지 살아남은 ← 물고기 수

        for (int i = 0; i < A.length; i++) {
            if (B[i] == 1) {
                right.push(A[i]);
                continue;
            }
            while (!right.isEmpty() && right.peek() < A[i]) right.pop();
            if (right.isEmpty()) leftAlive++;
        }
        return leftAlive + right.size();
    }
}
```

## note (오답노트)

### 1. 첫 오답: 한 번만 싸우고 끝냄 (`if` → `while`)

새로 온 ←는 이기면 **그다음 →와도 계속** 싸운다.

```
A = [1, 2, 3], B = [1, 1, 0]
첫 코드: 3이 2만 먹고 끝남 → 2마리
정답:    3이 2와 1을 모두 먹음 → 1마리
```

스택 문제에서 `pop`을 쓰면 묻는다: **"하나를 꺼낸 뒤 또 꺼내야 하는 경우가 있나?"**

### 2. 다시 짠 코드의 동작이 처음과 같았다

`pop` 후 다시 `push`하던 것을 `peek`으로 바꿨을 뿐 로직은 그대로였다. 고치기 전에 **틀리는 입력부터** 찾는다.

### 3. 중첩을 줄이는 법 (Code Health 8.7: 깊은 중첩, 복잡한 조건)

- 보기만 할 때는 `pop` 후 `push` 대신 **`peek`**.
- 반복을 멈추는 조건은 `break` 여러 개 대신 **`while` 조건**에 쓴다.
- 더 싸울 일이 없는 것은 스택에 넣지 않고 **개수만** 센다.

### 4. 제출 전 점검 (시험에서는 제출 후 고칠 수 없다고 생각한다)

| 확인할 것 | A | B | 답 |
|---|---|---|---|
| 1마리 | [5] | [0] | 1 |
| 모두 같은 방향 | [1, 2, 3] | [1, 1, 1] | 3 |
| 서로 멀어짐 | [1, 2] | [0, 1] | 2 |
| 마지막이 모두 먹음 | [1, 2, 3] | [1, 1, 0] | 1 |
| 먹다가 중간에 짐 | [5, 1, 2, 3] | [1, 1, 1, 0] | 1 |

### 오늘 외울 것

1. 스택에서 새 원소가 **여러 개를 연달아** 없앨 수 있으면 `while`.
2. 틀리면 코드를 고치기 전에 **반례부터** 만든다.
3. 제출 전에 **크기 1, 한쪽으로 쏠림, 연쇄 처리** 입력을 손으로 확인한다.
