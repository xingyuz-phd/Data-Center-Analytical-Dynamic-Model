# DC-RMS: Data Center Computing Load RMS Models

DC-RMS provides an open-source MATLAB RMS model of AI data center computing loads supplied by an uninterruptible power supply (UPS). 

**November 29, 2026 update.** We reduced the order of our earlier analytical model of data center computing loads to obtain a nine-state RMS-domain model. We also added comparisons between RMS and EMT simulation results.

The original analytical model used in the first version of the paper, including the SDCIB and IEEE 9-bus examples, is available in the [v1.0.0 release](https://github.com/xingyuz-phd/Data-Center-Analytical-Dynamic-Model/releases/tag/v1.0.0).

The PSCAD cases used to benchmark the RMS model are based on the [Generic EMT Modeling of Data Center Load repository](https://github.com/xingyuz-phd/Generic-EMT-Modeling-of-Data-Center-Load).

This repository accompanies the following paper on RMS model development, validation against EMT simulations, and analysis of how computing load fluctuations propagate to the grid.

> **Dynamic Modeling of Data Center Computing Loads for Power System Studies: From EMT to RMS**  
> Xingyu Zhao, Yingyi Tang and Junbo Zhao.    
> Thayer School of Engineering, Dartmouth College

## Data Center Computing Load Topology

The figure below shows the power path from the grid to the computing chips. In normal operation, a transformer feeds a centralized double-conversion uninterruptible power supply (UPS). Its active front end (AFE) converts grid AC to DC, and its voltage-source inverter (VSI) converts the DC-link voltage back to three-phase AC. A battery energy storage system (BESS) connects to the DC link through a bidirectional DC–DC converter and supplies the inverter during battery backup. In bypass mode, the transformer feeds the load directly through the bypass switch. Across phases $a$, $b$, and $c$, single-phase server power supply units (PSUs) convert AC to DC, and downstream DC–DC converters regulate the voltage supplied to the computing chips.

<p align="center">
  <img src="docs/figures/topology_datacenter.png" width="90%" alt="Grid-to-chip power path showing the centralized UPS, battery and bypass connections, and single-phase server power supplies distributed across three phases">
</p>

## From EMT to RMS

- **Simplify the inner current loops.** The inner current loops operate much faster than the outer voltage loops. Assuming ideal current tracking and negligible inductor energy, we replace the switching stages and inner current controllers with controlled current sources.

- **Average the PSU and downstream load dynamics.** We average the power-balance equations for each phase’s PSUs and downstream buck converters over one fundamental cycle. When the voltage and load envelopes vary slowly and the within-cycle ripple is small, averaging removes the explicit 120 Hz ripple while preserving the slower capacitor-energy and voltage-control dynamics.

- **Use one averaged model for all three phases.** Under balanced loading, identical phase parameters and initial averaged states yield the same averaged dynamics across phases.

- **Derive a DC-equivalent UPS model.** Balanced operation and fast grid synchronization allow us to eliminate the phase-angle and redundant q-axis dynamics while retaining the UPS capacitor-energy and voltage-control dynamics.

- **Assemble the per-unit RMS model.** The resulting differential-algebraic equations describe capacitor energy storage and power transfer between conversion stages in normal, battery backup, and bypass modes.

## RMS Model Benchmarking Against EMT Simulations

### 1. Load Transfer and Reconnection (`DC_RMS_Normal.m`)

Run `DC_RMS_Normal` from the `RMS` folder. The UPS now switches automatically based on the voltage ride-through (VRT) envelope. To study another sag or a sequence of disturbances, edit the time and voltage pairs in `grid_profile`. The benchmark uses a prescribed grid voltage, so it can compute the causal VRT commands before integrating the nine-state model. The EMT workbook is read only after integration for comparison.

- The VRT detector approximates the three-phase RMS meter with a trailing one-cycle average of squared voltage magnitudes at 64 samples per cycle. It holds the latest reading on the 0.5 ms control grid. The power equations use the unfiltered voltage. Set `vrt_cfg.window_s = 0` for an input that already includes measurement dynamics.
- The normal band of 0.90–1.10 p.u. resets the excursion timer. After the 1 s initialization gate, 0.2 s continuously outside the time-dependent envelope triggers backup. A continuous 0.5 s back inside the envelope initiates reconnection. A reversal cancels a pending change. At reconnection, battery support ramps down from the outgoing current. Another excursion can interrupt recovery.
- The RMS model retains its original stepped limits using MATLAB's `next` convention through the final 2 s points. To investigate the shorter timer caps configured in the archived PSCAD library, set `vrt_cfg.lv_cap = 1` and `vrt_cfg.hv_cap = 1.5` before calling `dc_vrt`. The caps can affect prolonged excursions.

For the supplied 0.45 p.u. sag the sampled model issues backup and reconnect commands at 2.2595 s and 3.5085 s, respectively. These are calculated times from the simulation start. Figure 1 shifts its horizontal origin by 1 s. The archived image below predates automatic switching. Run the script to regenerate the plots. Inspect `vrt.voltage`, `vrt.low`, `vrt.high`, `vrt.request`, `vrt.backup`, `vrt.trip` and `vrt.reconnect` for diagnostics. Run `test_dc_vrt` to check the detector without the EMT workbook.

The RMS model closely tracks the EMT results for grid voltage $V_g$, grid active power $p_g$, UPS DC-link voltage $v_{dc}$, and the average power-factor-correction (PFC) capacitor voltage $v_{pfc}^{av}$. The analytical envelope $v_{pfc}^{av} \pm \Delta v_{pfc}$ closely bounds the 120 Hz ($2\omega$) ripple in the EMT voltage waveform of each phase.

<p align="center">
  <img src="docs/figures/Fig1_VRT_1_to_5s.png" width="72%" alt="RMS and EMT responses during a voltage sag, transfer to battery backup, and grid reconnection">
</p>

### 2. Propagation of Computing Load Fluctuations (`DC_RMS_Normal.m`)

A 0.5 Hz square wave varies the three-phase computing demand $p_{chip,3\phi}$ between 0.18 and 0.78 p.u., with a 70% duty cycle, to represent recurring GPU workload swings. The RMS model reproduces how the downstream power supply units (PSUs) and the upstream UPS shape the power fluctuations observed at the grid connection.

<p align="center">
  <img src="docs/figures/Fig2_LoadProp_5_to_10s.png" width="72%" alt="Propagation of a square-wave computing load through the PSU and UPS to the grid">
</p>

### 3. Switching Between Normal and Bypass Modes (`DC_RMS_Bypass.m`)

The UPS starts in normal mode with $p_{chip,3\phi}=0.7$ p.u. At $t=0.5$ s, switching to bypass produces transients in $v_{dc}$ and $p_g$, while $v_{pfc}$ remains essentially unchanged. At $t=1.5$ s, the UPS returns to normal mode. As the voltage-source inverter (VSI) ramps its output current up from zero, all three quantities exhibit transients. The RMS model closely follows the EMT response during both transitions.

<p align="center">
  <img src="docs/figures/Fig3_Bypass_2_to_5s.png" width="72%" alt="RMS and EMT responses as the UPS switches to bypass and returns to normal mode">
</p>

### EMT Validation of Resonant Amplification at 6 Hz (`DC_RMS_Oscillation_Normal.m`)

With the VSI voltage-loop bandwidth set to 25 Hz, a 6 Hz sinusoidal perturbation of amplitude 0.02 p.u. is applied to $p_{chip,3\phi}$. The resulting grid active-power oscillation has **4.64 times the input amplitude in EMT** and **5.23 times the input amplitude in RMS**. The two responses also agree closely in phase. The EMT benchmark confirms the predicted amplification at 6 Hz, with the RMS model giving a somewhat higher gain.

<p align="center">
  <img src="docs/figures/Fig8_Normal_Oscillation_6Hz.png" width="72%" alt="RMS and EMT grid-power responses to a 6 Hz sinusoidal computing load perturbation">
</p>

## Repository Structure

```text
DC-RMS/
├── README.md
├── docs/figures/                           # PNG figures displayed below
├── EMT/                                    # PSCAD/EMTDC benchmark cases
│   ├── DC_EMT_lib.pslx                     # EMT component library
│   ├── DC_EMT_ws.pswx                      # PSCAD workspace
│   ├── DC_EMT_normal.pscx                  # Voltage sag and square-wave load cases
│   ├── DC_EMT_bypass.pscx                  # Normal-to-bypass and return transitions
│   └── DC_EMT_normal_oscillation.pscx      # 6 Hz load perturbation under weak VSI-PSU damping
│   └── DC_EMT_bypass_oscillation.pscx      # 3 Hz load perturbation under weak grid
└── RMS/                                    # MATLAB scripts, EMT reference data, and figures
    ├── DC_RMS_Normal.m                     # Figs. 1 and 2
    ├── dc_vrt.m                            # Voltage ride-through detector and timers
    ├── test_dc_vrt.m                       # Standalone VRT regression tests
    ├── DC_RMS_Bypass.m                     # Fig. 3
    ├── DC_RMS_Modal_Normal.m               # Figs. 4 and 5
    ├── DC_RMS_Modal_Bypass.m               # Figs. 6 and 7
    ├── DC_RMS_Oscillation_Normal.m         # Fig. 8
    ├── DC_RMS_Oscillation_Bypass.m         # Fig. 8
    ├── Normal_EMT_PerUnit_Data.xlsx
    ├── Bypass_EMT_PerUnit_Data.xlsx
    ├── Normal_Oscillation_EMT_PerUnit_Data.xlsx
    ├── Bypass_Oscillation_EMT_PerUnit_Data.xlsx
    └── Fig1_*.pdf ... Fig9_*.pdf            # Vector figures
```

## Citation

If you use the RMS model or the analyses in this repository, please cite the accompanying paper.

```bibtex
@misc{Zhao2026DCRMS,
  author        = {Zhao, Xingyu and Tang, Yingyi and Zhao, Junbo},
  title         = {Dynamic Modeling of Data Center Computing Loads for Power System Studies: From {EMT} to {RMS}},
  year          = {2026},
  month         = dec,
  eprint        = {2604.06624v3},
  archivePrefix = {arXiv},
  primaryClass  = {eess.SY},
  doi           = {10.48550/arXiv.2604.06624},
  url           = {https://arxiv.org/abs/2604.06624v3},
  note          = {Preprint under review}
}
```

If you use the PSCAD/EMTDC benchmark models, please also cite the paper describing the underlying EMT model.

```bibtex
@misc{Zhao2026DCEMT,
  author        = {Zhao, Xingyu and Tang, Yingyi and Zhao, Junbo},
  title         = {Open-Source Multi-Fidelity {EMT} Modeling of Data Center Loads for Power System Studies},
  year          = {2026},
  eprint        = {2611.10179},
  archivePrefix = {arXiv},
  primaryClass  = {eess.SY},
  doi           = {10.48550/arXiv.2611.10179},
  url           = {https://arxiv.org/abs/2611.10179}
}
```
