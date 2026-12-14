# 01. Solution 형태와 기본기

## 프로그래머스 기본 형태

```java
import java.util.*;

class Solution {
    public int solution(int[] nums) {
        int answer = 0;
        return answer;
    }
}
```

- `import java.util.*;` 는 **항상** 맨 위에.
- `class Solution` 은 public 아니어도 됨.
- 헬퍼 메서드는 같은 클래스 안에 둔다.
- 전역 변수는 `static` 보다 **인스턴스 필드** 권장
  (static 은 이전 테스트 케이스 값이 남을 수 있음).

```java
class Solution {
    int n;              // 필드
    boolean[] visited;

    public int solution(int n, int[][] edges) {
        this.n = n;
        visited = new boolean[n];
        return dfs(0);
    }

    int dfs(int v) { /* ... */ return 0; }
}
```

> `static` 필드를 쓰면 이전 테스트 값이 남을 수 있다.
> 쓴다면 solution() 시작에서 반드시 초기화.

## 반환 타입 변환

### List<Integer> → int[]

```java
List<Integer> list = new ArrayList<>();

// 1) 반복문 (가장 안전, 빠름)
int[] arr = new int[list.size()];
for (int i = 0; i < list.size(); i++) {
    arr[i] = list.get(i);
}

// 2) 스트림 (한 줄)
int[] arr2 = list.stream()
        .mapToInt(Integer::intValue)
        .toArray();
```

### int[] → List<Integer>

```java
int[] arr = {3, 1, 2};

List<Integer> list = new ArrayList<>();
for (int x : arr) list.add(x);

// 스트림
List<Integer> list2 = Arrays.stream(arr)
        .boxed()
        .collect(Collectors.toList());
```

> `Collectors` 는 `import java.util.stream.*;` 필요.

### List<String> → String[]

```java
List<String> list = new ArrayList<>();
String[] arr = list.toArray(new String[0]);
```

### List<int[]> → int[][]

```java
List<int[]> list = new ArrayList<>();
int[][] arr = list.toArray(new int[0][]);
```

### 기타

| 변환 | 코드 |
|---|---|
| String[] → List | `new ArrayList<>(Arrays.asList(arr))` |
| Set<Integer> → int[] | `set.stream().mapToInt(i -> i).toArray()` |
| int[] → long 합계 | `Arrays.stream(arr).asLongStream().sum()` |
| int[] 최대값 | `Arrays.stream(arr).max().getAsInt()` |
| int[] 합 | `Arrays.stream(arr).sum()` (int 결과) |

## int vs long, 오버플로

| 타입 | 범위 |
|---|---|
| int | 약 ±21억 (2.1 × 10^9) |
| long | 약 ±9.2 × 10^18 |

```java
Integer.MAX_VALUE   // 2147483647
Integer.MIN_VALUE   // -2147483648
Long.MAX_VALUE      // 9223372036854775807

int a = 100_000, b = 100_000;
long bad  = a * b;         // 오버플로 후 대입!
long good = (long) a * b;  // 10000000000
long lit  = 10_000_000_000L; // L 붙이기
```

- 곱하기/누적합이 10^9 넘을 수 있으면 **처음부터 long**.
- 최솟값 초기화: `int min = Integer.MAX_VALUE;`
- 최단거리 INF: `Integer.MAX_VALUE` 에 더하면 음수 됨.
  → `int INF = 1_000_000_000;` 처럼 여유 있게.

## Math

| 메서드 | 반환 | 예시 |
|---|---|---|
| `Math.max(a, b)` | 같은 타입 | `Math.max(3, 5)` → 5 |
| `Math.min(a, b)` | 같은 타입 | `Math.min(3, 5)` → 3 |
| `Math.abs(x)` | 같은 타입 | `Math.abs(-3)` → 3 |
| `Math.pow(a, b)` | **double** | `(int) Math.pow(2, 10)` |
| `Math.sqrt(x)` | **double** | `Math.sqrt(16)` → 4.0 |
| `Math.ceil(x)` | double | `Math.ceil(2.1)` → 3.0 |
| `Math.floor(x)` | double | `Math.floor(2.9)` → 2.0 |
| `Math.round(x)` | long (double 입력) | `Math.round(2.5)` → 3 |

```java
// 3개 이상 max
int m = Math.max(a, Math.max(b, c));

// pow 는 double → 캐스팅 필요
long p = (long) Math.pow(2, 40);

// 소수 판별에 sqrt 대신 i * i <= n 권장
for (int i = 2; (long) i * i <= n; i++) { }
```

> `Math.abs(Integer.MIN_VALUE)` 는 여전히 음수.

## 정수 나눗셈 / 나머지 (음수 주의)

```java
 7 / 2   //  3
-7 / 2   // -3  (0 방향으로 버림)
 7 % 3   //  1
-7 % 3   // -1  (부호는 왼쪽 피연산자 따라감)
 7 % -3  //  1
```

```java
// 항상 0 이상 나머지
int mod = ((x % m) + m) % m;
// 또는
int mod2 = Math.floorMod(x, m);

// 음수 내림 나눗셈
int q = Math.floorDiv(-7, 2);  // -4
```

## 올림 나눗셈

```java
// a, b 양수일 때 ceil(a / b)
int c1 = (a + b - 1) / b;

// double 쓰는 방법 (큰 수면 오차 위험)
int c2 = (int) Math.ceil((double) a / b);
```

- `a / b` 는 둘 다 int 면 **정수 나눗셈**.
- 실수 결과 원하면 `(double) a / b`.

## 모듈러 연산

```java
final int MOD = 1_000_000_007;
long r = (a * b) % MOD;          // a, b 를 long 으로
r = (r + MOD - x) % MOD;         // 뺄셈은 + MOD
```
