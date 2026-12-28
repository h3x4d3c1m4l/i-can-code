# Sample: an end quiz

Two steps, then the lesson's end quiz under a second `#` heading: one question to
pick an answer for and one to type an answer to.

```metadata
id: sample-end-quiz
icon: loop
```

## Counting with range

```metadata
type: info
id: range
emoji: "🔁"
```

`range(start, stop, step)` counts from `start` up to, **not including**, `stop`,
taking `step` at a time.

```python
for i in range(2, 8, 2):
    print(i)
```

## Counting down

```metadata
type: info
id: countdown
emoji: "🚀"
```

A negative `step` counts down. `range(3, 0, -1)` gives 3, 2 and 1.

# Eindquiz

## How many times does this print hello?

```metadata
type: quiz-choice
id: range-step
about: range
```

Everything under the lesson's second `#` heading is its end quiz, and every `##`
under it is one question: the heading is the question itself. A question is no
step, so it counts towards no progress and has no address of its own. Nothing may
stand between the quiz heading and its first question, and the heading's own text
is for whoever reads this file: the app names the quiz in the reader's language.

Prose and a worked example under the question are shown beside the choices.

```python
for i in range(2, 8, 2):
    print("hello")
```

```choices
- 2 times
* 3 times
- 4 times
- 6 times
```

```explanation
`range(2, 8, 2)` gives 2, 4 and 6. It stops *before* 8.
```

## What does `list(range(3, 0, -1))` give?

```metadata
type: quiz-answer
id: countdown-list
about: countdown
```

Every line of the `answer` block is an answer that counts. Only trailing spaces
are forgiven, so list every spelling you accept.

```answer
[3, 2, 1]
[3,2,1]
```
