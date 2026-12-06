import { randomUUID } from "node:crypto";
import { expect, test } from "@playwright/test";

async function criarConta(pagina, nome) {
    await pagina.goto("/");
    await pagina.getByRole("link", { name: "Criar conta", exact: true }).click();

    const formulario = pagina.locator("#form-acesso");
    await formulario.getByLabel("Nome completo").fill(nome);
    await formulario.getByLabel("E-mail").fill(`${randomUUID()}@nexofoco.test`);
    await formulario.locator("#senha").fill("nexofoco-e2e-123");
    await formulario.getByRole("button", { name: "Criar conta", exact: true }).click();

    await expect(pagina).toHaveURL(/\/dashboard$/);
    await expect(pagina.locator(".sidebar-profile strong")).toHaveText(nome);
}

test("cria uma conta e entra no dashboard", async ({ page }) => {
    await criarConta(page, "Pessoa de Teste");
    await expect(page.getByRole("status")).toHaveText(/Conta criada com sucesso/);
});

test("duas pessoas começam uma sessão e recebem o mesmo resumo", async ({
    page: anfitriao, browser, baseURL
}) => {
    const contextoConvidado = await browser.newContext({ baseURL });

    try {
        const convidado = await contextoConvidado.newPage();
        const nomeSala = `Revisão E2E ${randomUUID().slice(0, 8)}`;

        await test.step("Criar as duas contas", async () => {
            await Promise.all([
                criarConta(anfitriao, "Pessoa Anfitriã"),
                criarConta(convidado, "Pessoa Convidada")
            ]);
        });

        await test.step("Criar uma sala e entrar com o código", async () => {
            await anfitriao.getByRole("link", { name: "Criar uma sala", exact: true }).click();
            const formulario = anfitriao.locator("#form-criar");
            await formulario.getByLabel("Nome da sala").fill(nomeSala);
            await formulario.getByRole("button", { name: "Criar sala", exact: true }).click();

            await expect(anfitriao, "A sala criada deve abrir com um código do servidor")
                .toHaveURL(/\/salas\/[A-Z0-9]{6}$/);
            const codigoSala = anfitriao.locator("#codigo-sala");
            await expect(codigoSala).toHaveText(/^[A-Z0-9]{6}$/);

            const convite = convidado.locator("#form-codigo");
            await convite.getByLabel("Código da sala").fill((await codigoSala.innerText()).trim());
            await convite.getByRole("button", { name: "Entrar na sala", exact: true }).click();

            await expect(convidado).toHaveURL(anfitriao.url());
            await expect(convidado.getByRole("heading", { name: nomeSala, exact: true })).toBeVisible();
        });

        await test.step("Confirmar presença e começar a sessão", async () => {
            await Promise.all([
                anfitriao.getByRole("button", { name: "Estou pronto", exact: true }).click(),
                convidado.getByRole("button", { name: "Estou pronto", exact: true }).click()
            ]);

            await anfitriao.getByRole("button", { name: "Começar a sessão", exact: true }).click();
            await expect(anfitriao.locator("#relogio")).toBeVisible();
            await expect(convidado.locator("#relogio")).toBeVisible();
        });

        await test.step("Encerrar e conferir o resumo das duas pessoas", async () => {
            await anfitriao.locator("#botao-encerrar").click();
            await anfitriao.getByRole("button", { name: "Encerrar e salvar", exact: true }).click();

            await expect(anfitriao).toHaveURL(/\/historico\/\d+$/);
            await expect(convidado).toHaveURL(anfitriao.url());
            for (const pagina of [anfitriao, convidado]) {
                await expect(pagina.getByRole("heading", { name: nomeSala, exact: true })).toBeVisible();
                await expect(pagina.locator("#resumo-participantes")).toHaveText("2");
            }
        });
    } finally {
        await contextoConvidado.close();
    }
});
