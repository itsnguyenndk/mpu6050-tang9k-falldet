# Fall Detection device written in Verilog

## I. Introduction and Purpose

This repository contains a fall-detection prototype written in **Verilog** with the **Sipeed Tang Nano 9K** FPGA, **MPU-6050** 6-axis IMU, and an active low buzzer.

**Purpose & Motivation:**
- **Explore custom hardware design:** Building I2C protocol, FSM, and datapath from scratch to understand how the components communicate behind the scene rather than hiding behind abstractions. Because of FPGA's lack of abstraction and/or general-purpose code (much like AI hardware accelerators), this project is a small-scale way for me to explore custom hardware programming.


## II. Theoretical knowledge and Hypothesis

Through I2C data protocol, the FPGA Sipeed Tang Nano 9K will read the accelerometer data from the MPU 6050 Inertial Measurement Unit (IMU).

The usual formula for calculating the magnitude of the gravitational force is:

$$
\LARGE a_E = \sqrt{a_x^2 + a_y^2+a_z^2}
$$

*(E stands for Euclidean)*

However, implementing square root would add not only programming complexity, but also heavy programming overhead. So we would square both sides of the equation.

$$
\LARGE a^2_E = a_x^2 + a_y^2+a_z^2
$$

Despite that, this would also but a heavy strain on the chip. So we use a more efficient albeit less accurate formula **(Manhattan sum)**:

$$
\LARGE a_M = |a_x| + |a_y| + |a_z|
$$

#### Prove the lower bound of the Manhattan sum equation

We got:

$$
\Large a_M^2 = a_x^2 + a_y^2+a_z^2 + 2(|a_xa_y| + |a_ya_z| + |a_za_x|
)$$

$$
\Large ⇔a_M^2 = a^2_E + 2(|a_xa_y| + |a_ya_z| + |a_za_x|)
$$

From this, we got $a_M^2 \ge a^2_E$, with 2 sides are equal when at least two coordinates are equal to 0.

#### Prove the upper bound of the Manhattan sum equation

Applying the Bunyakovsky inequality, we have:

$$
\Large a_M^2 = (|a_x| + |a_y| + |a_z|)^2 \le (1^2+1^2+1^2)(a_x^2 + a_y^2+a_z^2)
$$

or

$$
\Large a_M^2 \le 3a^2_E
$$
thus, 
$$
\Large a_M \le \sqrt{3}a_E
$$

From these proofs, we can conclude that $a_E \le a_M \le \sqrt{3}a_E$. The manhattan sum will deviate at best 0% from the actual magnitude, and at worst 73.2%. To ensure centered accuracy, we apply a balancing coefficient, called $k$.

To find $k$, we have

$$
\Large 1 - k=k\sqrt{3}-1
$$

Solve for $k$,

$$
\Large k=\sqrt{3}-1≈0.732
$$

Applying the coefficient, the deviation lies around $\pm26.8\%$.



## III. Method

The fall detection device follows this architecture: 

`MPU-6050 IO CTRL` -> `I2C Master` -> `Fall detection logic` -> `Output`

### **Sensor sequencing**

### Writing to the sensor

Writing to the sensor will follow this sequence

`I2C_START` 

-> `MPU-6050 IO CTRL` send a write signal of `0xD0` to the sensor

-> `MPU-6050 IO CTRL` send the address it wanted to write to to the sensor (e.g. `0x1c` of `ACCEL_CONFIG`)

-> `MPU-6050 IO CTRL` send the data to the sensor

-> `STOP`

### Reading from the sensor

`I2C_START` 

-> `MPU-6050 IO CTRL` send a write signal of `0xD0` to the sensor

-> `MPU-6050 IO CTRL` send the address it wanted to read to to the sensor (e.g. `0x3B` of `ACCEL_XOUT_H`)

-> `MPU-6050 IO CTRL` send a **read** signal of `0xD1` to the sensor and then read data

### Acceleration magnitude
To avoid excessive processing overhead, Manhattan sum is used.
### $$a_M = |a_x| + |a_y| + |a_z|$$

However, as proven above, this formula will overestimate the magnitude by up to 73.2%. Thus a correction coefficient of 0.73 is applied to keep the bias around 1.0g instead of 1.3g.

The acceleration needs to be $\le0.5g$ to be counted as free fall, and $\ge4g$ to be counted as impact. 

### Fall states
| State | Condition to advance | Parameter |
|---|---|---|
| `IDLE` | magnitude below free-fall threshold | `FREEFALL_THRESHOLD` = 2048 |
| `FREEFALL` | stays below threshold for N consecutive samples, if not, back to `IDLE` | `FF_SAMPLE` = 3 |
| `IMPACT` | magnitude exceeds impact threshold within the window, otherwise back to `IDLE` | `IMPACT_THRESHOLD` = 16500, `IMPACT_TIMEOUT` = 120 samples |
| `SETTLE` | magnitude stays in the ~1g for N consecutive samples (any movement resets the count) | `NEAR_LO`-`NEAR_HI`, `STILL_TIME` = 100 samples |
| `ALARM` | active-low alarm output until `btn_s2` is pressed | N/A |

### Connecting inside a breadboard

![](./docs/tang9kport.webp)
*Figure 1: Tang Nano 9K Ports*

The I/O ports of the Tang Nano 9K are all multipurpose, so any IO ports would work. However, please match the ports with the verilog `.cst` file.

![](./media/IMG_1.jpg)
*Image 1: Real-life implemetation overview*

![](./media/IMG_3.jpg)
*Image 2: Close up of the MPU-6050 and active-low buzzer connection*

### Limitations
1. The magnitude error still depends on the orientation. The absolute accuracy of Euclidean magnitude cannot be achieved because of inherent hardware limitations.
2. The device was tested against a mattress to prevent damage to the breadboard, thus real world data might differ.
3. Inside [falldet_logic.v](./src/falldet_logic.v), the timer for `FREEFALL`, `IMPACT`, and `STILL` were manually tuned.

## IV. Conclusion
This project taught me not only about basic FPGA development and I2C data communication protocol, but also the trade-off between absolute accuracy and optimization. Applying the quick Manhattan sum with correcting coefficient instead of Euclidean magnitutes reduces arc routing overhead from **42k** to **~5.4k** while keeping the fall detection working fairly accurate.