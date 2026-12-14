# 02. String 과 char

## String 핵심 메서드

| 메서드 | 반환 | 예시 (`s = "hello"`) |
|---|---|---|
| `length()` | int | `5` (메서드! 배열은 `.length`) |
| `charAt(i)` | char | `s.charAt(1)` → `'e'` |
| `substring(a)` | String | `s.substring(2)` → `"llo"` |
| `substring(a, b)` | String | `s.substring(1, 3)` → `"el"` |
| `indexOf(str)` | int | `s.indexOf("l")` → 2, 없으면 -1 |
| `indexOf(str, from)` | int | `s.indexOf("l", 3)` → 3 |
| `lastIndexOf(str)` | int | `s.lastIndexOf("l")` → 3 |
| `contains(str)` | boolean | `s.contains("ell")` → true |
| `startsWith(p)` | boolean | `s.startsWith("he")` |
| `endsWith(p)` | boolean | `s.endsWith("lo")` |
| `replace(a, b)` | String | `s.replace("l", "L")` → `"heLLo"` |
| `toUpperCase()` | String | `"HELLO"` |
| `toLowerCase()` | String | |
| `trim()` | String | 앞뒤 공백 제거 |
| `isEmpty()` | boolean | 길이 0 인지 |
| `toCharArray()` | char[] | |
| `repeat(n)` | String | `"ab".repeat(3)` → `"ababab"` (Java 11+) |

- `substring(a, b)` : **a 포함, b 미포함**.
- String 은 불변. `s.replace(...)` 결과를 **다시 대입**해야 함.

```java
s = s.replace("a", "b");   // O
s.replace("a", "b");       // X 효과 없음
```

## split

```java
String s = "a b  c";
String[] p1 = s.split(" ");   // [a, b, , c]
String[] p2 = s.split(" +");  // [a, b, c]  정규식
String[] p3 = s.trim().split("\\s+");

"a.b.c".split("\\.");  // . 은 이스케이프
"a|b".split("\\|");    // | 도 이스케이프
"abc".split("");       // [a, b, c]

"a,b,,".split(",");     // [a, b]  끝 빈칸 버려짐
"a,b,,".split(",", -1); // [a, b, , ] 유지
```

> 정규식 특수문자 `. | * + ? ( ) [ ] { } ^ $ \`
> 는 `"\\."` 처럼 이스케이프.

## 비교: equals vs ==

```java
String a = "hi";
String b = new String("hi");
a == b         // false (참조 비교)
a.equals(b)    // true  (내용 비교) ← 항상 이것
a.equalsIgnoreCase("HI")  // true
```

## compareTo (사전순)

```java
"apple".compareTo("banana")  // 음수 (apple 이 앞)
"b".compareTo("a")           // 양수
"abc".compareTo("abc")       // 0
"ab".compareTo("abc")        // 음수 (짧은 쪽 앞)
```

- `a.compareTo(b) < 0` → a 가 사전순 앞.
- 숫자 문자열은 사전순 주의: `"10" < "9"`.

## join / valueOf

```java
String[] arr = {"a", "b", "c"};
String.join(",", arr);           // "a,b,c"

List<String> list = List.of("x", "y");
String.join("-", list);          // "x-y"

String.valueOf(123);      // "123"
String.valueOf('a');      // "a"
String.valueOf(charArr);  // char[] → String
new String(charArr);      // 같은 결과
```

## char 순회

```java
for (char c : s.toCharArray()) { }

for (int i = 0; i < s.length(); i++) {
    char c = s.charAt(i);
}

// chars(): IntStream
long cnt = s.chars().filter(c -> c == 'a').count();
```

## char 연산

char 는 사실상 정수 (유니코드 값).

```java
char c = 'c';
int idx = c - 'a';          // 2 (알파벳 인덱스)
int d = '7' - '0';          // 7 (숫자 문자 → int)
char next = (char) (c + 1); // 'd' (캐스팅 필수)
char fromIdx = (char) ('a' + 3); // 'd'

int[] cnt = new int[26];
for (char ch : s.toCharArray()) cnt[ch - 'a']++;
```

| 값 | 코드 |
|---|---|
| 'A' | 65 |
| 'a' | 97 |
| '0' | 48 |

> `'a' + 1` 은 **int 98**. 문자로 쓰려면 `(char)`.
> `"" + 'a' + 1` → `"a1"`, `'a' + 1 + ""` → `"98"`.

## Character 메서드

| 메서드 | 설명 |
|---|---|
| `Character.isDigit(c)` | 숫자인지 |
| `Character.isLetter(c)` | 문자인지 |
| `Character.isLetterOrDigit(c)` | 문자/숫자 |
| `Character.isUpperCase(c)` | 대문자인지 |
| `Character.isLowerCase(c)` | 소문자인지 |
| `Character.isWhitespace(c)` | 공백인지 |
| `Character.toUpperCase(c)` | char 반환 |
| `Character.toLowerCase(c)` | char 반환 |
| `Character.getNumericValue(c)` | `'7'` → 7 |

```java
// 대소문자 뒤집기
char t = Character.isUpperCase(c)
        ? Character.toLowerCase(c)
        : Character.toUpperCase(c);
```

## StringBuilder

문자열 이어붙이기/수정은 무조건 이것.

```java
StringBuilder sb = new StringBuilder();
sb.append("ab").append(1).append('c'); // "ab1c"
sb.insert(0, "X");      // "Xab1c"
sb.reverse();           // "c1baX"
sb.deleteCharAt(0);     // "1baX"
sb.setCharAt(0, 'Z');   // "ZbaX"
sb.delete(1, 3);        // "ZX"  [1, 3) 삭제
sb.length();            // 2
sb.charAt(0);           // 'Z'
sb.indexOf("X");        // 1
String res = sb.toString();
```

| 메서드 | 설명 |
|---|---|
| `append(x)` | 끝에 추가 (체이닝 가능) |
| `insert(i, x)` | i 위치에 삽입 |
| `reverse()` | 뒤집기 (자기 자신 변경) |
| `deleteCharAt(i)` | i 번째 삭제 |
| `delete(a, b)` | [a, b) 삭제 |
| `setCharAt(i, c)` | i 번째 교체 (void) |
| `setLength(0)` | 비우기 |
| `toString()` | String 변환 |

```java
// 팰린드롬 확인
boolean pal = new StringBuilder(s)
        .reverse().toString().equals(s);

// 마지막 문자 제거
if (sb.length() > 0) sb.setLength(sb.length() - 1);
```

> `sb.equals(other)` 는 내용 비교 안 함!
> `sb.toString().equals(...)` 로 비교.

## 숫자 ↔ 문자열

| 변환 | 코드 |
|---|---|
| String → int | `Integer.parseInt("123")` |
| String → long | `Long.parseLong("123")` |
| String → double | `Double.parseDouble("1.5")` |
| int → String | `String.valueOf(n)` / `"" + n` |
| int → String | `Integer.toString(n)` |
| char → int | `c - '0'` |
| int(0~9) → char | `(char) ('0' + d)` |

### 진법 변환

```java
Integer.toBinaryString(10);   // "1010"
Integer.toOctalString(8);     // "10"
Integer.toHexString(255);     // "ff"
Integer.toString(10, 3);      // "101" (3진법)
Long.toString(n, 2);          // long 2진

Integer.parseInt("1010", 2);  // 10
Integer.parseInt("ff", 16);   // 255
Long.parseLong("101", 3);     // 10

Integer.bitCount(10);         // 2 (1 의 개수)
```

### 자릿수 다루기

```java
// 각 자리 합
int sum = 0;
while (n > 0) {
    sum += n % 10;
    n /= 10;
}

// 문자열로 바꿔서
for (char c : String.valueOf(n).toCharArray()) {
    sum += c - '0';
}
```

### 왼쪽 0 채우기

```java
String.format("%05d", 42);    // "00042"
String.format("%8s", Integer.toBinaryString(5))
      .replace(' ', '0');     // "00000101"
String.format("%.2f", 3.14159); // "3.14"
```
