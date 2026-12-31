# remark-plurimath smoke fixture

Inline math: $x^2 + 1$ and $\frac{a}{b}$.

Display math:

$$
\sum_{i=1}^{n} i = \frac{n(n+1)}{2}
$$

Fenced math (parsed as a `math` node by remark-math, or as a `code` node
with `lang: "math"` without remark-math):

```math
E = mc^2
```
