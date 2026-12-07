// The tally clicker's window of digit wheels (ADR-058): each wheel rolls to its digit and the zeros in front stay
// dark. A number with decimals, or past four digits, is shown as it is. `counted` false shows all four dark zeros.
const el = (tag, cls, ...children) => {
  const node = document.createElement(tag)
  if (cls) node.className = cls
  node.append(...children)
  return node
}

export function drawWheels(wheels, value, text, counted = true) {
  if (!Number.isInteger(value) || value > 9999) {
    if (!wheels.querySelector(".wheels-text")) wheels.replaceChildren(el("span", "wheels-text tabular-nums"))
    wheels.querySelector(".wheels-text").textContent = text
    return
  }
  if (wheels.querySelectorAll(".wheel").length !== 4) {
    wheels.replaceChildren(...Array.from({ length: 4 }, () =>
      el("span", "wheel", el("span", "wheel-strip", ...Array.from({ length: 10 }, (_, digit) => el("span", "", String(digit)))))))
  }
  const digits = String(value).padStart(4, "0")
  const shown = counted ? String(value).length : 0
  wheels.querySelectorAll(".wheel").forEach((wheel, i) => {
    wheel.querySelector(".wheel-strip").style.setProperty("--digit", digits[i])
    wheel.toggleAttribute("data-lead", i < 4 - shown)
  })
}
