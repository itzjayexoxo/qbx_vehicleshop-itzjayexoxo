(() => {
    'use strict';

    const resource = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'qbx_vehicleshop';
    const tablet = document.getElementById('tablet');
    const modalLayer = document.getElementById('modalLayer');
    const modalForm = document.getElementById('modalForm');
    const testDrivePill = document.getElementById('testDrivePill');

    const state = {
        open: false,
        page: 'browse',
        shop: null,
        vehicles: [],
        currentVehicle: null,
        ownedVehicles: [],
        financedVehicles: [],
        selectedFinanceId: null,
        modal: null,
    };

    const money = (value) => `$${Math.max(0, Number(value) || 0).toLocaleString('en-US')}`;
    const escapeHtml = (value) => String(value ?? '').replace(/[&<>'"]/g, (char) => ({ '&':'&amp;', '<':'&lt;', '>':'&gt;', "'":'&#39;', '"':'&quot;' })[char]);

    async function post(endpoint, data = {}) {
        try {
            const response = await fetch(`https://${resource}/${endpoint}`, {
                method: 'POST',
                headers: { 'Content-Type': 'application/json; charset=UTF-8' },
                body: JSON.stringify(data),
            });
            return await response.json().catch(() => ({}));
        } catch (error) {
            console.error(`[${resource}] NUI request failed: ${endpoint}`, error);
            return { ok: false };
        }
    }

    function setPage(page) {
        state.page = page;
        document.querySelectorAll('.page').forEach((element) => element.classList.toggle('is-active', element.id === `${page}Page`));
        document.querySelectorAll('.nav-item').forEach((button) => button.classList.toggle('is-active', button.dataset.page === page));
        if (page === 'owned') renderOwnedVehicles();
        if (page === 'finance') renderFinancedVehicles();
    }

    function openTablet(payload, initialPage = 'browse') {
        state.open = true;
        state.shop = payload.shop || null;
        state.vehicles = Array.isArray(payload.vehicles) ? payload.vehicles : [];
        state.currentVehicle = payload.currentVehicle || state.vehicles[0] || null;
        state.ownedVehicles = Array.isArray(payload.ownedVehicles) ? payload.ownedVehicles : [];
        state.financedVehicles = Array.isArray(payload.financedVehicles) ? payload.financedVehicles : [];
        state.selectedFinanceId = state.financedVehicles[0]?.id ?? null;

        document.getElementById('brandTitle').textContent = payload.branding?.title || 'Pink Motors';
        document.getElementById('brandSubtitle').textContent = payload.branding?.subtitle || 'Drive in style ♡';
        document.getElementById('bankBalance').textContent = money(payload.bankBalance);
        document.getElementById('ownedCount').textContent = state.ownedVehicles.length;
        document.getElementById('financeCount').textContent = state.financedVehicles.length;

        populateCategories(payload.categories || []);
        renderVehicleList();
        renderVehicleDetail();
        renderOwnedVehicles();
        renderFinancedVehicles();
        closeModal();
        setPage(initialPage);

        tablet.classList.remove('is-hidden');
        tablet.setAttribute('aria-hidden', 'false');
    }

    function closeTablet(notifyGame = true) {
        if (!state.open) return;
        state.open = false;
        closeModal();
        tablet.classList.add('is-hidden');
        tablet.setAttribute('aria-hidden', 'true');
        if (notifyGame) post('close');
    }

    function populateCategories(categories) {
        const select = document.getElementById('categoryFilter');
        const unique = new Map();
        categories.forEach((category) => unique.set(category.key, category.label));
        select.innerHTML = '<option value="all">All categories</option>' + [...unique.entries()]
            .sort((a, b) => a[1].localeCompare(b[1]))
            .map(([key, label]) => `<option value="${escapeHtml(key)}">${escapeHtml(label)}</option>`).join('');
    }

    function filteredVehicles() {
        const term = document.getElementById('vehicleSearch').value.trim().toLowerCase();
        const category = document.getElementById('categoryFilter').value;
        return state.vehicles.filter((vehicle) => {
            const matchesTerm = !term || `${vehicle.brand} ${vehicle.name} ${vehicle.model}`.toLowerCase().includes(term);
            return matchesTerm && (category === 'all' || vehicle.category === category);
        });
    }

    function renderVehicleList() {
        const vehicles = filteredVehicles();
        const list = document.getElementById('vehicleList');
        document.getElementById('vehicleResultCount').textContent = `${vehicles.length} vehicle${vehicles.length === 1 ? '' : 's'}`;

        if (!vehicles.length) {
            list.innerHTML = '<div class="empty-state"><span>♡</span><h3>No matching vehicles</h3><p>Try another search or category.</p></div>';
            return;
        }

        list.innerHTML = vehicles.map((vehicle) => `
            <button class="vehicle-card ${state.currentVehicle?.model === vehicle.model ? 'is-selected' : ''}" data-model="${escapeHtml(vehicle.model)}">
                <span class="vehicle-card-icon">🚘</span>
                <span><h4>${escapeHtml(vehicle.brand)} ${escapeHtml(vehicle.name)}</h4><p>${escapeHtml(vehicle.categoryLabel || vehicle.category)}</p></span>
                <span class="vehicle-card-price"><strong>${money(vehicle.price)}</strong><small>♡</small></span>
            </button>`).join('');

        list.querySelectorAll('.vehicle-card').forEach((button) => button.addEventListener('click', () => selectVehicle(button.dataset.model)));
    }

    function selectVehicle(model) {
        const vehicle = state.vehicles.find((entry) => entry.model === model);
        if (!vehicle) return;
        state.currentVehicle = vehicle;
        renderVehicleList();
        renderVehicleDetail();
        post('selectVehicle', { model });
    }

    function renderVehicleDetail() {
        const vehicle = state.currentVehicle;
        const actionGrid = document.getElementById('actionGrid');
        if (!vehicle) {
            document.getElementById('vehicleName').textContent = 'No vehicle selected';
            actionGrid.innerHTML = '';
            return;
        }

        document.getElementById('vehicleCategory').textContent = vehicle.categoryLabel || vehicle.category || 'Vehicle';
        document.getElementById('vehicleName').textContent = vehicle.name;
        document.getElementById('vehicleBrand').textContent = vehicle.brand;
        document.getElementById('vehiclePrice').textContent = money(vehicle.price);
        document.getElementById('minimumDeposit').textContent = money(Math.ceil(vehicle.price * ((state.shop?.minimumDown || 10) / 100)));
        document.getElementById('vehicleModel').textContent = vehicle.model.toUpperCase();

        const isManaged = state.shop?.type !== 'free-use';
        const actions = [];
        if (state.shop?.enableTestDrive) actions.push({ key: 'testDrive', icon: '♡', title: 'Test Drive', text: isManaged ? 'Send a customer for a test drive' : 'Experience it before buying' });
        if (isManaged) {
            actions.push({ key: 'sell', icon: '🛍', title: 'Sell Vehicle', text: 'Complete a customer purchase' });
        } else if (state.shop?.enableBuy) {
            actions.push({ key: 'buy', icon: '💗', title: 'Buy Vehicle', text: 'Purchase this vehicle outright' });
        }
        if (state.shop?.enableFinance) actions.push({ key: 'finance', icon: '◆', title: 'Finance Vehicle', text: isManaged ? 'Create a customer finance plan' : 'Choose a flexible payment plan' });

        actionGrid.style.gridTemplateColumns = `repeat(${Math.max(1, Math.min(actions.length, 3))}, 1fr)`;
        actionGrid.innerHTML = actions.map((action) => `
            <button class="action-button" data-action="${action.key}">
                <span class="action-icon">${action.icon}</span>
                <span><strong>${action.title}</strong><small>${action.text}</small></span>
                <span class="arrow">›</span>
            </button>`).join('');
        actionGrid.querySelectorAll('.action-button').forEach((button) => button.addEventListener('click', () => handleShopAction(button.dataset.action)));
    }

    function handleShopAction(action) {
        const vehicle = state.currentVehicle;
        if (!vehicle) return;
        const managed = state.shop?.type !== 'free-use';

        if (action === 'buy') {
            showModal({
                icon: '💗', title: `Buy ${vehicle.brand} ${vehicle.name}?`, description: `This purchase will cost ${money(vehicle.price)}.`, confirmText: 'Buy vehicle',
                onConfirm: async () => { await post('shopAction', { action, model: vehicle.model }); closeTablet(false); }
            });
            return;
        }

        if (action === 'finance') {
            const minDown = Math.ceil(vehicle.price * ((state.shop?.minimumDown || 10) / 100));
            const fields = [
                { name: 'downPayment', label: `Down payment (minimum ${money(minDown)})`, type: 'number', min: minDown, max: vehicle.price, value: minDown },
                { name: 'payments', label: `Number of payments (2-${state.shop?.maximumPayments || 24})`, type: 'number', min: 2, max: state.shop?.maximumPayments || 24, value: 12 },
            ];
            if (managed) fields.push({ name: 'playerId', label: 'Customer server ID', type: 'number', min: 1, value: '' });
            showModal({
                icon: '◆', title: `Finance ${vehicle.name}`, description: 'Choose the deposit and number of recurring payments.', fields, confirmText: 'Create finance plan',
                onConfirm: async (values) => {
                    await post('shopAction', { action, model: vehicle.model, downPayment: Number(values.downPayment), payments: Number(values.payments), playerId: Number(values.playerId) || null });
                    closeTablet(false);
                }
            });
            return;
        }

        if (managed && (action === 'testDrive' || action === 'sell')) {
            showModal({
                icon: action === 'testDrive' ? '♡' : '🛍',
                title: action === 'testDrive' ? 'Customer test drive' : 'Sell to customer',
                description: `Enter the nearby customer's server ID for the ${vehicle.brand} ${vehicle.name}.`,
                fields: [{ name: 'playerId', label: 'Customer server ID', type: 'number', min: 1 }],
                confirmText: action === 'testDrive' ? 'Start test drive' : 'Complete sale',
                onConfirm: async (values) => { await post('shopAction', { action, model: vehicle.model, playerId: Number(values.playerId) }); closeTablet(false); }
            });
            return;
        }

        post('shopAction', { action, model: vehicle.model });
        closeTablet(false);
    }

    function renderOwnedVehicles() {
        const grid = document.getElementById('ownedVehicleGrid');
        const empty = document.getElementById('ownedEmpty');
        document.getElementById('ownedCount').textContent = state.ownedVehicles.length;
        if (!state.ownedVehicles.length) {
            grid.innerHTML = '';
            empty.classList.remove('is-hidden');
            return;
        }
        empty.classList.add('is-hidden');
        grid.innerHTML = state.ownedVehicles.map((vehicle) => `
            <article class="collection-card">
                <div class="collection-car-icon">🚘</div>
                <h3>${escapeHtml(vehicle.brand)} ${escapeHtml(vehicle.name)}</h3>
                <p class="brand">${escapeHtml(vehicle.model)}</p>
                <span class="plate-badge">${escapeHtml(vehicle.plate || 'NO PLATE')}</span>
            </article>`).join('');
    }

    function renderFinancedVehicles() {
        const list = document.getElementById('financeVehicleList');
        document.getElementById('financeCount').textContent = state.financedVehicles.length;
        if (!state.financedVehicles.length) {
            list.innerHTML = '<div class="finance-empty"><span>◆</span><h3>No active finance</h3><p>You have no financed vehicles.</p></div>';
            document.getElementById('financeDetail').innerHTML = '<div class="finance-empty"><span>♡</span><h3>All paid up</h3><p>Your active finance agreements will appear here.</p></div>';
            return;
        }
        if (!state.financedVehicles.some((vehicle) => vehicle.id === state.selectedFinanceId)) state.selectedFinanceId = state.financedVehicles[0].id;

        list.innerHTML = state.financedVehicles.map((vehicle) => `
            <button class="finance-row ${vehicle.id === state.selectedFinanceId ? 'is-selected' : ''}" data-id="${vehicle.id}">
                <span class="finance-row-icon">💎</span>
                <span><h4>${escapeHtml(vehicle.brand)} ${escapeHtml(vehicle.name)}</h4><p>Plate: ${escapeHtml(vehicle.plate || 'UNKNOWN')}</p></span>
                <strong>${money(vehicle.balance)}</strong>
            </button>`).join('');
        list.querySelectorAll('.finance-row').forEach((button) => button.addEventListener('click', () => { state.selectedFinanceId = Number(button.dataset.id); renderFinancedVehicles(); }));
        renderFinanceDetail();
    }

    function renderFinanceDetail() {
        const detail = document.getElementById('financeDetail');
        const vehicle = state.financedVehicles.find((entry) => entry.id === state.selectedFinanceId);
        if (!vehicle) return;
        const totalPayments = Math.max(Number(vehicle.paymentsLeft) || 1, 1);
        const progress = Math.max(8, Math.min(100, 100 - (totalPayments * 3)));
        detail.innerHTML = `
            <div class="finance-hero"><div class="finance-hero-icon">🎀</div><div><h3>${escapeHtml(vehicle.brand)} ${escapeHtml(vehicle.name)}</h3><p>Plate: ${escapeHtml(vehicle.plate || 'UNKNOWN')}</p></div><span class="active-badge">ACTIVE</span></div>
            <div class="finance-stats">
                <div class="stat-card"><small>Remaining balance</small><strong>${money(vehicle.balance)}</strong></div>
                <div class="stat-card"><small>Recurring payment</small><strong>${money(vehicle.paymentAmount)}</strong></div>
                <div class="stat-card"><small>Payments left</small><strong>${Number(vehicle.paymentsLeft) || 0}</strong></div>
            </div>
            <div class="progress-wrap"><div class="progress-meta"><span>Finance progress</span><strong>${Math.round(progress)}%</strong></div><div class="progress-track"><div class="progress-fill" style="width:${progress}%"></div></div></div>
            <div class="finance-actions"><button id="makePaymentButton" class="finance-action">♡ Make a payment</button><button id="payoffButton" class="finance-action">◆ Pay off vehicle</button></div>`;
        document.getElementById('makePaymentButton').addEventListener('click', () => showPaymentModal(vehicle));
        document.getElementById('payoffButton').addEventListener('click', () => showPayoffModal(vehicle));
    }

    function showPaymentModal(vehicle) {
        showModal({
            icon: '♡', title: 'Make a finance payment', description: `The minimum payment is ${money(vehicle.paymentAmount)}.`,
            fields: [{ name: 'amount', label: 'Payment amount', type: 'number', min: vehicle.paymentAmount, max: Math.max(vehicle.paymentAmount, vehicle.balance - 1), value: vehicle.paymentAmount }],
            confirmText: 'Make payment',
            onConfirm: async (values) => { const result = await post('financePayment', { vehId: vehicle.id, amount: Number(values.amount) }); applyFinanceRefresh(result); closeModal(); }
        });
    }

    function showPayoffModal(vehicle) {
        showModal({
            icon: '◆', title: 'Pay off this vehicle?', description: `This will charge the remaining balance of ${money(vehicle.balance)}.`, confirmText: 'Pay off vehicle',
            onConfirm: async () => { const result = await post('financePayoff', { vehId: vehicle.id }); applyFinanceRefresh(result); closeModal(); }
        });
    }

    function applyFinanceRefresh(result) {
        if (Array.isArray(result?.financedVehicles)) state.financedVehicles = result.financedVehicles;
        if (Array.isArray(result?.ownedVehicles)) state.ownedVehicles = result.ownedVehicles;
        if (Number.isFinite(result?.bankBalance)) document.getElementById('bankBalance').textContent = money(result.bankBalance);
        renderOwnedVehicles();
        renderFinancedVehicles();
    }

    function showModal(options) {
        state.modal = options;
        document.getElementById('modalIcon').textContent = options.icon || '♡';
        document.getElementById('modalEyebrow').textContent = options.eyebrow || 'PINK MOTORS';
        document.getElementById('modalTitle').textContent = options.title || 'Confirm action';
        document.getElementById('modalDescription').textContent = options.description || '';
        document.getElementById('modalConfirm').textContent = options.confirmText || 'Confirm';
        modalForm.innerHTML = (options.fields || []).map((field) => `
            <label class="field-label">${escapeHtml(field.label)}
                <input name="${escapeHtml(field.name)}" type="${field.type || 'text'}" ${field.min !== undefined ? `min="${field.min}"` : ''} ${field.max !== undefined ? `max="${field.max}"` : ''} value="${escapeHtml(field.value ?? '')}" required>
            </label>`).join('');
        modalLayer.classList.remove('is-hidden');
        setTimeout(() => {
            const input = modalForm.querySelector('input');
            const screen = document.querySelector('.tablet-screen');
            if (input) input.focus({ preventScroll: true });
            if (screen) {
                screen.scrollTop = 0;
                screen.scrollLeft = 0;
                setTimeout(() => { screen.scrollTop = 0; screen.scrollLeft = 0; }, 120);
            }
        }, 50);
    }

    function closeModal() {
        state.modal = null;
        modalLayer.classList.add('is-hidden');
        modalForm.innerHTML = '';
        const screen = document.querySelector('.tablet-screen');
        if (screen) { screen.scrollTop = 0; screen.scrollLeft = 0; }
    }

    async function confirmModal() {
        if (!state.modal) return;
        const values = Object.fromEntries(new FormData(modalForm).entries());
        const fields = [...modalForm.querySelectorAll('input')];
        if (fields.some((field) => !field.checkValidity())) {
            fields.find((field) => !field.checkValidity())?.reportValidity();
            return;
        }
        const callback = state.modal.onConfirm;
        if (typeof callback === 'function') await callback(values);
    }

    function updateTestDrive(seconds) {
        seconds = Math.max(0, Number(seconds) || 0);
        if (seconds <= 0) {
            testDrivePill.classList.add('is-hidden');
            return;
        }
        const minutes = Math.floor(seconds / 60).toString().padStart(2, '0');
        const remainder = Math.floor(seconds % 60).toString().padStart(2, '0');
        document.getElementById('testDriveTime').textContent = `${minutes}:${remainder}`;
        testDrivePill.classList.remove('is-hidden');
    }

    document.getElementById('closeButton').addEventListener('click', () => closeTablet(true));
    document.getElementById('modalClose').addEventListener('click', closeModal);
    document.getElementById('modalCancel').addEventListener('click', closeModal);
    document.getElementById('modalConfirm').addEventListener('click', confirmModal);
    document.getElementById('vehicleSearch').addEventListener('input', renderVehicleList);
    document.getElementById('categoryFilter').addEventListener('change', renderVehicleList);
    document.querySelectorAll('.nav-item').forEach((button) => button.addEventListener('click', () => setPage(button.dataset.page)));

    window.addEventListener('keydown', (event) => {
        if (event.key !== 'Escape') return;
        if (!modalLayer.classList.contains('is-hidden')) closeModal(); else closeTablet(true);
    });

    window.addEventListener('message', (event) => {
        const message = event.data || {};
        if (message.action === 'openShop') openTablet(message.payload || {}, 'browse');
        if (message.action === 'openFinance') openTablet(message.payload || {}, 'finance');
        if (message.action === 'close') closeTablet(false);
        if (message.action === 'testDriveTimer') updateTestDrive(message.seconds);
    });
})();
