const { randomBytes } = require('node:crypto');
const { mkdtempSync } = require('node:fs');
const { resolve } = require('node:path');
const { chromium } = require('../.kube/browser/node_modules/playwright-core');

async function main() {
  const browser = await chromium.launch({
    executablePath: process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE || undefined,
    headless: true,
  });
  const page = await browser.newPage({ viewport: { width: 1400, height: 900 } });
  page.setDefaultTimeout(25000);
  const base = 'http://127.0.0.1:8080';
  const email = 'course-browser-' + randomBytes(5).toString('hex') + '@example.com';
  const password = randomBytes(12).toString('hex');
  let step = 'registration';

  const openPopup = (text) => page.locator('.profile__add-block')
    .filter({ hasText: text }).getByRole('button').click();
  const operation = page.getByText('Учебная операция', { exact: false }).first();

  try {
    await page.goto(base + '/registration');
    const registration = { name: 'Course', surname: 'Browser', email, password, confirmPassword: password };
    for (const [field, value] of Object.entries(registration)) {
      await page.locator(`input[name="${field}"]`).fill(value);
    }
    await page.locator('button[type="submit"]').click();
    await page.waitForURL('**/profile');

    step = 'category';
    await openPopup('Добавить категории');
    await page.locator('input[name="category"]').fill('Учебная категория');
    await page.locator('select.add-category-popup__select-type').selectOption('income');
    await page.locator('.add-category-popup__save-category-btn').click();
    await page.locator('.profile__category')
      .getByText('Учебная категория', { exact: true }).waitFor();

    step = 'operation';
    await openPopup('Добавить операцию');
    const popup = page.locator('.add-operation-popup');
    await popup.locator('input[name="name"]').fill('Учебная операция');
    await popup.locator('input[name="date"]').fill(new Date().toISOString().slice(0, 10));
    await popup.locator('input[name="amount"]').fill('42.35');
    await popup.locator('select[name="categoryId"]').selectOption({ label: 'Учебная категория (доход)' });
    await popup.locator('.add-operation-popup__save-operation-btn').click();
    await operation.waitFor();

    step = 'reload and sign in';
    await page.reload();
    await operation.waitFor();
    await page.getByRole('button', { name: 'Выход', exact: true }).click();
    await page.goto(base + '/login');
    await page.locator('input[name="email"]').fill(email);
    await page.locator('input[name="password"]').fill(password);
    await page.locator('input[type="submit"]').click();
    await page.waitForURL('**/profile');
    await operation.waitFor();

    step = 'screenshot';
    const dir = mkdtempSync(resolve(__dirname, '../artifacts/kubernetes-course/browser.'));
    await page.screenshot({ path: resolve(dir, 'profile.png'), fullPage: true });
    console.log('PASS Chromium: registration, category, operation, reload, logout, login, persisted operation');
    console.log(`Evidence: ${dir}`);
  } catch (error) {
    // Playwright traces can include values typed into form fields.
    console.error(`FAIL Chromium at ${step} (${error.name})`);
    process.exitCode = 1;
  } finally {
    await browser.close();
  }
}

main().catch((error) => {
  console.error(`FAIL Chromium startup (${error.name})`);
  process.exitCode = 1;
});
