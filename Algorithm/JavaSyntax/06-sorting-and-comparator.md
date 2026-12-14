# 06. 정렬과 Comparator

## Comparator 규칙 한 줄

`compare(a, b)` 가 **음수면 a 가 앞**, 양수면 b 가 앞, 0 이면 같음.

- 오름차순: `(a, b) -> Integer.compare(a, b)`
- 내림차순: `(a, b) -> Integer.compare(b, a)`
- 외우는 법: **a, b 순서 그대로 = 오름차순, 뒤집으면 내림차순**.

## 정렬 대상별 메서드

| 대상 | 정렬 |
|---|---|
| `int[]` | `Arrays.sort(a)` (오름차순만) |
| `Integer[]`, `String[]`, `int[][]` | `Arrays.sort(a, cmp)` |
| `List<T>` | `list.sort(cmp)` / `Collections.sort(list, cmp)` |

## 람다 Comparator

```java
Integer[] a = {3, 1, 2};
Arrays.sort(a, (x, y) -> y - x);          // 내림차순
Arrays.sort(a, (x, y) -> Integer.compare(y, x));

String[] s = {"bb", "a", "ccc"};
Arrays.sort(s, (x, y) -> x.length() - y.length());
Arrays.sort(s, (x, y) -> y.compareTo(x)); // 사전 역순
```

## Comparator 정적 메서드

```java
List<String> words = new ArrayList<>();

// 길이 오름차순
words.sort(Comparator.comparingInt(String::length));

// 길이 오름차순, 같으면 사전순
words.sort(Comparator.comparingInt(String::length)
        .thenComparing(Comparator.naturalOrder()));

// 길이 내림차순
words.sort(Comparator.comparingInt(String::length)
        .reversed());
```

| 메서드 | 설명 |
|---|---|
| `Comparator.comparingInt(f)` | int 키로 비교 |
| `Comparator.comparingLong(f)` | long 키 |
| `Comparator.comparing(f)` | Comparable 키 (String 등) |
| `.thenComparing(f 또는 cmp)` | 2차 기준 |
| `.thenComparingInt(f)` | 2차 int 키 |
| `.reversed()` | 전체 뒤집기 |
| `Comparator.naturalOrder()` | 오름차순 |
| `Comparator.reverseOrder()` | 내림차순 |
| `Collections.reverseOrder()` | 내림차순 (같음) |

### reversed() 함정

`.reversed()` 는 **그때까지의 체인 전체**를 뒤집는다.

```java
// 의도: 길이 오름차순, 같으면 사전 역순
Comparator<String> c1 =
        Comparator.comparingInt(String::length)
        .thenComparing(Comparator.reverseOrder());
// O. 2차 기준만 역순

Comparator<String> c2 =
        Comparator.comparingInt(String::length)
        .thenComparing(x -> x)
        .reversed();
// X. 길이까지 내림차순이 됨
```

### 람다 타입 추론 실패

```java
// 컴파일 에러: x 가 Object 로 추론됨
// Comparator.comparingInt(x -> x[0]).reversed();

// 타입 명시
Comparator<int[]> c =
        Comparator.comparingInt((int[] x) -> x[0])
        .reversed();
```

> 헷갈리면 **그냥 람다 하나로 직접 쓰는 게 제일 안전**.

## 다중 키 정렬 (직접 쓰기)

```java
int[][] p = {{1, 5}, {1, 3}, {0, 9}};

// [0] 오름차순 → [1] 내림차순
Arrays.sort(p, (a, b) -> {
    if (a[0] != b[0])
        return Integer.compare(a[0], b[0]);
    return Integer.compare(b[1], a[1]);
});
// [[0, 9], [1, 5], [1, 3]]
```

```java
// 문자열: 길이 오름차순 → 사전순
Arrays.sort(s, (a, b) -> {
    if (a.length() != b.length())
        return a.length() - b.length();
    return a.compareTo(b);
});
```

## Comparable (클래스에 기본 순서)

```java
class Person implements Comparable<Person> {
    String name;
    int age;

    Person(String name, int age) {
        this.name = name;
        this.age = age;
    }

    // 나이 오름차순, 같으면 이름순
    @Override
    public int compareTo(Person o) {
        if (age != o.age)
            return Integer.compare(age, o.age);
        return name.compareTo(o.name);
    }
}

List<Person> ps = new ArrayList<>();
Collections.sort(ps);        // compareTo 사용
ps.sort(null);               // 같음
```

- `Comparable` : 클래스 안에 `compareTo(o)` 1개.
- `Comparator` : 밖에서 `compare(a, b)` 전달.
- 둘 다 있으면 넘겨준 Comparator 가 우선.

## 뺄셈 비교의 오버플로 함정

```java
int a = Integer.MAX_VALUE, b = -1;
a - b                  // 음수 (오버플로!)
Integer.compare(a, b)  // 양수 (정확)
```

- `a - b` 는 **값 범위가 작을 때만** (예: 0 ~ 10^9 이하 양수끼리).
- 음수 섞이거나 큰 값이면 무조건 `Integer.compare`.
- long 은 `(int) (a - b)` 금지 → `Long.compare(a, b)`.
- double 은 `Double.compare(a, b)`.

## 안정 정렬 (stable)

| 정렬 | 알고리즘 | 안정? |
|---|---|---|
| `Arrays.sort(int[])` 등 기본형 | Dual-Pivot Quick | X (상관 없음) |
| `Arrays.sort(Object[])` | TimSort | **O** |
| `Collections.sort` / `list.sort` | TimSort | **O** |

- 안정 정렬: 비교 결과가 같으면 **원래 순서 유지**.
- 활용: "점수 내림차순, 같으면 입력 순서" →
  점수만 비교해도 됨.

```java
Integer[] idx = {0, 1, 2, 3};
int[] score = {50, 80, 50, 90};
Arrays.sort(idx, (x, y) -> score[y] - score[x]);
// [3, 1, 0, 2]  (0, 2 는 원래 순서 유지)
```

## 인덱스 정렬 패턴

값은 그대로 두고 **인덱스 순서**만 얻을 때.

```java
int[] val = {30, 10, 20};
Integer[] order = new Integer[val.length];
for (int i = 0; i < val.length; i++) order[i] = i;
Arrays.sort(order, (x, y) -> val[x] - val[y]);
// order = [1, 2, 0]
```

> 람다 안에서 쓰는 지역 변수는 **effectively final**
> 이어야 함 (재대입 X).
