# Finanzas & Gastos

[![Demo de Finanzas & Gastos](docs/preview.webp)](docs/demo.mp4)

es una aplicación de administración financiera personal orientada al control de gastos, simulación de amortizaciones de deuda y estimación de capacidad crediticia. Su objetivo principal es ayudar al usuario a conocer su nivel de endeudamiento, estimar su liquidez real y proyectar cuándo estará libre de deudas.

---
### 1. Funcionalidades Principales

#### A. Dashboard y Capacidad Crediticia

- **Cálculo de Liquidez Real**: Resta de los ingresos mensuales el total de los gastos fijos y las cuotas de tarjetas del mes en curso para mostrar la liquidez disponible.
- **Porcentaje de Endeudamiento y Nivel de Riesgo**: Analiza automáticamente la relación entre ingresos y egresos, clasificando el riesgo financiero del usuario en **Bajo**, **Medio** o **Alto** (por ejemplo, si el endeudamiento supera el 40% o 60%).
- **Alertas Tempranas**: Muestra en la pantalla principal las próximas cuotas a vencer en los siguientes 45 días y los préstamos o cuentas por cobrar que se encuentran en estado de mora.

#### B. Gestión de Tarjetas de Crédito y Amortizaciones

- **Control de Cupos**: Registra el cupo total e indica el cupo disponible y la deuda acumulada de cada tarjeta en tiempo real.
- **Simulación de Compras a Cuotas**: Registra compras específicas en las tarjetas y genera tablas de amortización calculando automáticamente el valor de cada cuota mensual (dividiendo capital e intereses programados).
- **Monitoreo de Compras Activas**: Agrupa las compras que aún tienen cuotas pendientes por pagar y muestra su saldo restante.

#### C. Control de Flujo de Caja (Ingresos y Gastos Fijos)

- **Registro de Ingresos**: Permite ingresar entradas de dinero puntuales por mes o marcar ingresos recurrentes/fijos para estimar el presupuesto base.
- **Registro de Gastos Fijos**: Permite registrar las obligaciones fijas recurrentes o gastos específicos de un mes determinado.

#### D. Ahorros y Metas

- **Bolsillos de Ahorro**: Permite crear metas de ahorro personalizadas (ej. fondo de emergencia, viajes) y registrar el saldo acumulado en cada bolsillo.

#### E. Préstamos y Cuentas por Cobrar

- **Seguimiento de Deudores**: Controla el saldo pendiente que otras personas le deben al usuario, clasificando su estado (Al día o En Mora).

#### F. Analíticas y Simulaciones de Pago de Deuda

- **Proyección de Pago de Deudas**: Utilizando la liquidez libre calculada, el usuario puede realizar simulaciones aplicando un porcentaje de abono extra a sus deudas (bajo el método bola de nieve o amortización acelerada) para estimar y visualizar gráficamente en qué mes y año quedará completamente libre de deudas.
