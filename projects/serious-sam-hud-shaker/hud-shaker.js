(() => {
  const weaponBox = document.getElementById("weaponBox");
  const ammoNumber = document.getElementById("ammoNumber");
  const fireButton = document.getElementById("fireButton");

  const shakeAmountSlider = document.getElementById("shakeAmount");
  const shakeAmountValue = document.getElementById("shakeAmountValue");

  const fireIntervalSlider = document.getElementById("fireInterval");
  const fireIntervalValue = document.getElementById("fireIntervalValue");

  const shakeTimeSlider = document.getElementById("shakeTime");
  const shakeTimeValue = document.getElementById("shakeTimeValue");

  let ammo = 500;
  let shakeAmount = Number(shakeAmountSlider.value);
  let fireInterval = Number(fireIntervalSlider.value);
  let shakeTime = Number(shakeTimeSlider.value);

  let changedAt = -Infinity;
  let animationFrame = null;
  let firingTimer = null;

  const reducedMotion =
    window.matchMedia &&
    window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  function renderAmmo() {
    // ammoNumber.textContent = String(ammo).padStart(3, "0");
    ammoNumber.textContent = String(ammo);
  }

  function renderSettings() {
    shakeAmountValue.textContent = shakeAmount.toFixed(1) + " px";
    fireIntervalValue.textContent = fireInterval + " ms";
    shakeTimeValue.textContent = (shakeTime / 1000).toFixed(1) + " s";
  }

  function hashRandom(seed, shift) {
    let value = seed | 0;
    value = (value ^ (value >> shift)) & 1023;
    return value / 1023;
  }

  function animateShake(now) {
    const elapsed = now - changedAt;

    if (reducedMotion || elapsed > shakeTime || shakeAmount <= 0) {
      weaponBox.style.transform = "translate(0px, 0px)";
      animationFrame = null;
      return;
    }

    const multiplier =
      ((shakeTime - elapsed) / shakeTime) * shakeAmount;

    const randomizer =
      ((now * 0.511) | 0) *
      Math.max(shakeAmount, 0.5) *
      Math.max(ammo, 1);

    const randomX = hashRandom(randomizer, 9);
    const randomY = hashRandom(randomizer, 7);

    const x = (randomX - 0.5) * multiplier;
    const y = (randomY - 0.5) * multiplier;

    weaponBox.style.transform =
      `translate(${x.toFixed(2)}px, ${y.toFixed(2)}px)`;

    animationFrame = requestAnimationFrame(animateShake);
  }

  function triggerShake() {
    changedAt = performance.now();

    if (animationFrame === null && !reducedMotion && shakeAmount > 0) {
      animationFrame = requestAnimationFrame(animateShake);
    }
  }

  function shoot() {
    ammo--;

    if (ammo <= 0) {
      ammo = 500;
    }

    renderAmmo();
    triggerShake();
  }

  function startFiring(event) {
    if (event) {
      event.preventDefault();
    }

    if (firingTimer !== null) {
      return;
    }

    shoot();
    firingTimer = setInterval(shoot, fireInterval);
  }

  function stopFiring() {
    if (firingTimer !== null) {
      clearInterval(firingTimer);
      firingTimer = null;
    }
  }

  fireButton.addEventListener("pointerdown", event => {
    if (fireButton.setPointerCapture && event.pointerId !== undefined) {
      fireButton.setPointerCapture(event.pointerId);
    }

    startFiring(event);
  });

  fireButton.addEventListener("pointerup", stopFiring);
  fireButton.addEventListener("pointercancel", stopFiring);
  fireButton.addEventListener("lostpointercapture", stopFiring);

  window.addEventListener("blur", stopFiring);

  document.addEventListener("visibilitychange", () => {
    if (document.hidden) {
      stopFiring();
    }
  });

  shakeAmountSlider.addEventListener("input", () => {
    const value = Number(shakeAmountSlider.value);

    shakeAmount = Number.isFinite(value)
      ? Math.max(0, Math.min(40, value))
      : 8;

    renderSettings();

    if (shakeAmount <= 0) {
      weaponBox.style.transform = "translate(0px, 0px)";
    }
  });

  fireIntervalSlider.addEventListener("input", () => {
    const value = Number(fireIntervalSlider.value);

    fireInterval = Number.isFinite(value)
      ? Math.max(20, Math.min(500, value))
      : 100;

    renderSettings();

    if (firingTimer !== null) {
      clearInterval(firingTimer);
      firingTimer = setInterval(shoot, fireInterval);
    }
  });

  shakeTimeSlider.addEventListener("input", () => {
    const value = Number(shakeTimeSlider.value);

    shakeTime = Number.isFinite(value)
      ? Math.max(100, Math.min(4000, value))
      : 2000;

    renderSettings();
  });

  renderAmmo();
  renderSettings();
})();
