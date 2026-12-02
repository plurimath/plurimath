"""Regenerate exact H.1 derivative and variance fixtures without the Ruby engine.
Run: python3 spec/support/gum_h1_reference.py
Profile input variances remain explicit in the fixture. No normative text copied.
"""
from fractions import Fraction as F
from pathlib import Path
import json

path = Path(__file__).resolve().parents[1] / "fixtures/evaluation/gum_h1.json"
data = json.loads(path.read_text())
n = 9
means = list(map(F, ["50000623", "215", "0", "0", "0.0000115", "-0.1", "0", "0", "0"]))

def term(indices):
    return tuple(indices.count(i) for i in range(n))

polynomial = {term([]): -F(50000000), term([0]): F(1), term([1]): F(1),
              term([2]): F(1), term([3]): F(1), term([0, 7, 5]): -F(1),
              term([0, 7, 6]): -F(1), term([0, 4, 8]): -F(1)}

def derivative(poly, i):
    result = {}
    for powers, coefficient in poly.items():
        if powers[i]:
            exponents = list(powers)
            exponents[i] -= 1
            result[tuple(exponents)] = coefficient * powers[i]
    return result

def evaluate(poly):
    result = F(0)
    for powers, coefficient in poly.items():
        for value, power in zip(means, powers):
            coefficient *= value ** power
        result += coefficient
    return result

data["estimate"] = str(evaluate(polynomial))
data["gradient"] = [str(evaluate(derivative(polynomial, i))) for i in range(n)]
data["hessian"] = [[str(evaluate(derivative(derivative(polynomial, i), j)))
                    for j in range(n)] for i in range(n)]
data["third"] = [[[str(evaluate(derivative(derivative(derivative(polynomial, i), j), k)))
                  for k in range(n)] for j in range(n)] for i in range(n)]
for profile in data["profiles"]:
    v = list(map(F, profile["variance"]))
    S, A, T = means[0], means[4], means[5]
    # Factored moment identity, independent of the derivative contraction.
    first = v[0] + sum(v[1:4]) + S*S*(v[7]*T*T + v[8]*A*A)
    correction = S*S*(v[7]*(v[5]+v[6]) + v[8]*v[4]) + v[0]*(T*T*v[7]+A*A*v[8])
    profile["first_variance"] = str(first)
    profile["second_variance"] = str(first + correction)

# The Amd.1 H.1.7 ellipsis filled (plurimath#527): the correction above is
# the amendment's two non-negligible second-order terms plus the negligible
# standard-coupling remainder. Derivation narrative:
# docs/gum-evaluation.adoc, "The Amd.1 H.1.7 second-order terms".
data["metadata"] = {
    "derivation": "docs/gum-evaluation.adoc#the-amd1-h17-second-order-terms (plurimath#527)",
    "correction_terms": {
        "alpha_s_x_delta_theta": "S^2 u(alpha_s)^2 u(delta_theta)^2",
        "theta_x_delta_alpha": "S^2 u(delta_alpha)^2 (u(theta0)^2 + u(Delta)^2)",
        "standard_couplings_remainder": "u(S)^2 (theta0^2 u(delta_alpha)^2 + alpha_s^2 u(delta_theta)^2), negligible",
    },
    "estimate_correction": "zero: every diagonal second derivative of (H.3) vanishes",
    "verification": {
        "monte_carlo": {
            "trials": 2000000, "seed": 20261202,
            "estimate_nm": "50000838.0", "standard_uncertainty_nm": "33.82",
            "pdfs": "GUM H.1 inputs (normal, rectangular, U-shaped); agrees with GUF2 within 0.02 nm",
        },
        "jcgm101_table11_mcm_nm": "36",
        "note": "The Table 11 figure is a finite-sample MCM standard deviation under heavy-tailed Student-t inputs; a distinct vector column, never equated with GUF2.",
    },
    "sources": [
        "JCGM 100:2008 H.1 (Equations H.3, H.5; Table H.1)",
        "JCGM 100:2008/Amd.1:2026 (NOTE 1 to 4.1.4; H.1.7)",
        "JCGM 101:2008 (Table 10; Table 11)",
        "GUM 5:2026 (Table 8.1)",
    ],
}
path.write_text(json.dumps(data, separators=(",", ":")) + "\n")
