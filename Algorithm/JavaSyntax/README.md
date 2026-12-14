# Java 코딩테스트 문법 노트

자동완성 없이 손으로 쓸 수 있도록 **API 이름과 시그니처** 위주로 정리.
알고리즘 풀이에 필요한 문법만 다룬다.

## 파일 목록

| 파일 | 내용 |
|---|---|
| [01-io-and-basics](01-io-and-basics.md) | Solution 형태, 반환 타입 변환, 오버플로, Math, 나눗셈 |
| [02-string-and-char](02-string-and-char.md) | String 메서드, split, char 연산, StringBuilder, 진법 변환 |
| [03-arrays](03-arrays.md) | 선언, 정렬, fill, 복사(깊은 복사), 출력, binarySearch, dx/dy |
| [04-list-set-map](04-list-set-map.md) | ArrayList, Collections, HashSet, HashMap, TreeMap/TreeSet |
| [05-stack-queue-deque-heap](05-stack-queue-deque-heap.md) | ArrayDeque 스택/큐/덱, PriorityQueue, BFS, 다익스트라 |
| [06-sorting-and-comparator](06-sorting-and-comparator.md) | Comparator, 다중 키 정렬, Comparable, 오버플로, 안정 정렬 |
| [07-common-mistakes](07-common-mistakes.md) | 자주 하는 실수 체크리스트와 수정법 |
| [08-cheatsheet](08-cheatsheet.md) | 시험 직전 한 화면 요약 |

## 읽는 순서

1. **01 → 06** 순서대로 한 파일씩 (각 5~10분).
2. 다 읽었으면 **07** 로 실수 패턴 점검.
3. 시험 전날·당일엔 **08** 만 반복.
4. 막히는 API 가 있으면 해당 파일로 돌아가서 확인.

## 외울 때 팁

- 코드 블록을 **보지 않고 종이에 써 본 뒤** 대조하기.
- 표의 메서드 이름만 가리고 설명 보고 떠올리기.
- `import java.util.*;` 하나면 거의 다 된다.
  (`Collectors` 쓸 때만 `java.util.stream.*` 추가)
