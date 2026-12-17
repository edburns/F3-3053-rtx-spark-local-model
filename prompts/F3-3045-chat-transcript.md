# Chat transcript: RTX Spark laptop, Synergy, Windows activation, and running Qwen3.6 27B locally

**Participants:** Ed Burns and Claude
**Dates:** October 15 – November 21, 2026
**Related Jira issues:** F3-3040 (Ask Symless for arm64 binary), F3-3045 (Create tutorial for getting started based on John Davies's content)

> Notes on this transcript:
> - Tool activity (web searches, Jira calls) is summarized in *italic brackets*.
> - Screenshots Ed shared are described in brackets.
> - Inline source citations from the original replies are omitted; each reply's source list is kept.

---

## Part 1: How beefy is this laptop?

### Ed

Consider these hardware specs for a Windows laptop. How beefy are they?

```
Device name WIN-A5LS2VOQT67 Processor NVIDIA RTX Spark N1X (6144-core GPU, 20-core CPU) (4.00 GHz) Installed RAM 32.0 GB (16.4 GB usable) Device ID CCE0ECE8-CC9E-489C-AACB-9EA3FC2606A2 Product ID 00330-50000-00000-AAOEM System type 64-bit operating system, ARM-based processor Pen and touch Pen and touch support with 10 touch points
Edition Windows 11 Enterprise Version 26H1 Installed on 9/25/2026 OS build 28000.2704 Experience Windows Feature Experience Pack 1000.26100.335.0
```

### Claude

*[Searched the web: NVIDIA RTX Spark N1X laptop specs review]*

**Short answer: top-tier silicon paired with a mid-tier memory configuration.** The processor is the most powerful option available. The memory is the limiting factor.

**The chip is the best N1X you can get.** NVIDIA offers the RTX Spark N1X in two versions: one with 6,144 GPU cores and a 20-core CPU, and another with 5,120 GPU cores and an 18-core CPU. Yours is the higher one. It pairs a 20-core Grace Arm CPU with a Blackwell RTX GPU that has 6,144 CUDA cores and 5th-gen Tensor Cores supporting FP4, linked over NVLink-C2C, in a 45–80 W power envelope. For GPU performance, 6,144 CUDA cores matches a desktop RTX 5070, but NVIDIA itself compares the chip to the laptop RTX 5070, which is the smaller part. That puts it in the range of a solid gaming or creator laptop, inside a thin Arm machine.

**The memory is where it falls short.** This tier supports up to 128 GB of LPDDR5x-9400 unified memory, and yours has 32 GB. The "16.4 GB usable" line matters a lot. Since this is unified memory, about half of it appears to be reserved for the GPU, so Windows and your applications only get around 16 GB. In practice:
- **Dev workloads** such as an IDE, a JVM or two, Docker/WSL, Teams, and a browser will feel tight at 16 GB. You'll hit memory pressure well before the CPU is a bottleneck.
- **Local AI**, which is the main reason this platform exists, is limited by capacity. A 32 GB laptop runs smaller models than a 128 GB one no matter how quick its GPU is. Roughly, 7–14B models at 4-bit quantization will run well. Mid-20B models are a squeeze. 70B-class models are out of reach.
- It's worth checking whether the GPU reservation can be adjusted in firmware or the NVIDIA control panel. Task Manager's GPU "shared memory" figure will show you the actual split.

**Other things to keep in mind:**
- It's Arm. Native Arm64 JDKs and toolchains are fine, but anything x86-only runs under Prism emulation. CUDA on Windows on Arm is new: the 616.00 developer preview driver was the build that brought CUDA 13.4 to Windows on Arm, so make sure you're on a current driver.
- Thermals were rough on early hardware. On a prototype Surface Laptop Ultra, the CPU drew about 38 W until some X925 cores reached 98–100°C, and the fans only ramped up after throttling had already started. Retail firmware may behave better, but sustained all-core loads probably won't hold the 4.0 GHz headline clock.
- Windows 11 Enterprise 26H1 (build 28000) is the new Arm-focused release line, so it's current.

**Bottom line:** Compute-wise, it's near the top of what a thin laptop can do in late 2026. Memory-wise, it's effectively a 16 GB machine with a GPU borrowing the other half. If you have any say in the configuration, 64 GB or more is what makes this platform worthwhile.

Sources:
- [The FPS Review – NVIDIA confirms RTX Spark N1X specs](https://www.thefpsreview.com/?p=153500)
- [HotHardware – HP RTX Spark laptops](https://hothardware.com/news/hp-ridiculously-thin-rtx-spark-laptops-coming)
- [WhatPSU – RTX Spark at Computex 2026](https://in.whatpsu.com/articles/2920-NVIDIA-at-Computex-2026-Hands-On-with-RTX-Spark-Gaming-DLSS-45-and-More)
- [HWBusters – RTX Spark prototype thermals](https://hwbusters.com/news/an-unreleased-rtx-spark-laptop-got-a-month-of-testing-and-the-cpu-lives-at-100c/)
- [fone.tips – NVIDIA N1X explained](https://fone.tips/nvidia-n1x-explained/)

### Ed

Can more ram be added?

### Claude

No. On RTX Spark machines the LPDDR5x is soldered to the board right next to the N1X package, which is what lets it serve as fast unified memory for both the CPU and GPU. There are no SO-DIMM slots, so the capacity you buy is the capacity you keep. Some of these laptops, like the Surface Laptop Ultra, advertise a replaceable SSD, but that applies to storage only, not RAM.

What you can do:

- **Change the CPU/GPU split.** The ~16 GB usable figure comes from how the 32 GB is divided between Windows and the GPU, not from the physical limit. Check the firmware/UEFI settings or the NVIDIA app for a GPU memory allocation option. If your workloads are mostly IDE, JVM, and containers rather than local models, moving more toward the CPU side would help noticeably.
- **Speed up paging.** A fast Gen5 NVMe makes the page file less painful, but it doesn't replace real RAM.
- **Move heavy work elsewhere.** Run big containers, builds, or larger models on a remote box or desktop and keep the laptop as the front end.
- **Choose a bigger configuration.** If this is a work-issued machine and memory pressure is a real problem, the only true fix is a 64 or 128 GB unit, so ask for that in the next request.

### Ed

This is a work issued machine. I thought the 32 GB was pretty small.

### Claude

Your instinct is right. On this platform 32 GB is small, and probably smaller than it would be on a conventional laptop. On an x86 machine with a discrete GPU, 32 GB would all go to Windows and your apps, with the GPU bringing its own VRAM. Here the GPU shares that 32 GB, so you end up with what is effectively a 16 GB workstation attached to a GPU that has about 16 GB of its own. The chip supports up to 128 GB, and 32 GB is the floor for the top-tier N1X, so you got the best processor with the least memory it ships with. For a machine meant to run local models and CUDA work, that combination doesn't make much sense.

If you push back with IT or your manager, these points are the strongest:

- **Memory can't be added later.** The RAM is soldered, so the configuration chosen now is the one you'll have for the life of the machine.
- **The usable figure is what matters.** Windows reports 16.4 GB usable, which is lower than many standard-issue developer laptops.
- **Your actual workload needs more.** Copilot SDK and Java development means an IDE, multiple JVMs, containers or WSL, and local model experiments, all running at once on that 16 GB.
- **The configuration doesn't fit the platform.** RTX Spark's main selling point is large unified memory for local AI, and that's the part this machine lacks.

64 GB is a reasonable ask. 128 GB is easy to justify if local model work is part of your job.

I can draft the request to IT or your manager if you'd like.

### Ed

Putting JDK work aside, what kind of local models will run on this?

### Claude

*[Searched the web: best open-weight local LLMs 16GB VRAM October 2026]*

With roughly 16 GB available to the GPU, the main question is how much of each model fits in memory. The GPU is fast enough to run anything that fits. Here's how it breaks down.

**Runs well**
- **Small dense models, 7–14B, at 4–5-bit quantization.** These fit with room for context. A guide to 16 GB machines describes this tier as the comfort zone, enough for a 14B-class model that handles coding, drafting, and analysis. Phi-4 fits here; it needs about 8GB at Q4 and is pitched at laptops with limited VRAM.
- **Mid-size mixture-of-experts models.** These are the best fit for this machine because only a fraction of their parameters are active per token, so they run quickly even though they're larger overall. Examples:
  - gpt-oss-20b, OpenAI's smaller open-weight reasoning model, was designed for 16GB devices, though it leaves very little memory margin.
  - Gemma 4 26B-A4B comes to about 13.9GB with the IQ4_XS quant.

**Possible but tight**
- **Dense 27–32B models**, such as Gemma 4 27B or GLM-5.1 32B. These need around 16GB at Q4, so on your machine they mean dropping to 3-bit quants, using short context windows, and closing other apps. Context length matters because the KV cache grows with it, and a long conversation can push a model that loads fine into running out of memory.

**Won't run**
- 70B-class dense models, and the large open-weight MoE models like DeepSeek V4, Kimi K2.6, and the full GLM-5.1. Those need datacenter hardware, multiple A100s or H100s. A 128 GB RTX Spark could handle some of them, which is the main reason the 128 GB configuration exists.

**Non-LLM workloads** such as Whisper-class speech-to-text, embedding models for RAG, and Stable Diffusion/Flux-class image generation at standard resolutions all run well here.

**Software support on Arm is the open question.** CUDA on Windows on Arm only arrived with recent driver builds, so before you count on GPU acceleration, check that your runtime (Ollama, LM Studio, llama.cpp) ships an Arm64 build with CUDA support. If you install one that falls back to CPU-only, a model that should be fast will run slowly.

A practical starting point is gpt-oss-20b or Gemma 4 26B-A4B for general and reasoning tasks, plus a 14B coding model. That combination covers most of what this machine can do.

Sources:
- [Atomic Chat – Best Local LLMs for 16GB](https://atomic.chat/blog/guides/best-local-llm-16gb)
- [FrankX – Best Local LLM 2026](https://frankx.ai/blog/best-local-llm-2026)
- [Fungies – Best Open Source LLMs for Local Inference](https://fungies.io/?p=40725)
- [Fungies – Best Open Source LLMs 2026](https://fungies.io/best-open-source-llms-2026-benchmarks-comparison/)
- [BenchLM – Best Local LLMs](https://www.benchlm.ai/best/local-llm)

### Ed

Given the RAM constraint, and the fact that this probably has an NVMe SSD, what about using the OS level paging to make up for the absence of RAM. Why would that not "just work"?

### Claude

Paging works when the working set fits in RAM and the overflow is memory you rarely touch, so the OS can push it to disk and leave it there. LLM inference does the opposite. To generate each token, the model has to read essentially all of its weights. If part of the model lives on the SSD, every token forces those pages back in and pushes other pages out, so the system thrashes.

**Bandwidth.** Token generation is limited by memory bandwidth, not compute. The rough ceiling is tokens per second ≈ memory bandwidth ÷ bytes read per token.
- Unified LPDDR5x on this chip: roughly 250–300 GB/s.
- A Gen5 NVMe: about 14 GB/s at its sequential peak, and much less for the scattered 4 KB reads that page faults produce.

That's a gap of 20× or more in the best case. A model that runs at 20 tok/s in RAM would drop to around one token per second, or slower, once it spills to disk.

**Latency and granularity.** A DRAM access takes about 100 ns. An NVMe page fault takes tens of microseconds, roughly 500× longer, and it happens one 4 KB page at a time through the kernel's fault path. The GPU can't wait efficiently on that.

**The GPU side doesn't page to disk at all.** CUDA allocations for weights and the KV cache are normally pinned, non-pageable memory. The Windows display driver model (WDDM) can shuffle GPU allocations around, but it doesn't swap a running kernel's working set to the SSD. CUDA's ability to oversubscribe memory transparently has historically been a Linux feature, and I wouldn't count on it in a brand-new Windows on Arm CUDA stack. In practice, allocations that exceed the GPU's share simply fail with an out-of-memory error instead of slowing down.

**Writes wear out the SSD.** If the KV cache or activations spilled to swap, you'd be writing to the SSD continuously, which is bad for the drive's lifespan.

#### Where the idea partly works

- **Memory-mapped weights.** llama.cpp-style runtimes `mmap` the model file. Weights are read-only, so the OS can evict them for free and read them back from the file without a write-back. This is the clean version of what you're describing.
- **Large MoE models.** Only the experts selected for each token get read, so a model much bigger than RAM can stream from NVMe at a few tokens per second. People run this way on purpose. It's slow but usable for batch jobs, and unusable for interactive chat or agent loops.
- **CPU/GPU layer splits.** You can keep some layers on the GPU and run the rest on the CPU from RAM. That's slower than running everything on the GPU, but it stays in DRAM and avoids disk.

#### For your dev workload

Paging works better here, but the JVM is a weak spot. Garbage collection walks the whole heap, so a partly swapped-out heap gives you long GC pauses. An idle IDE or browser tabs paging out is fine. A busy build or test JVM paging out is not.

Paging gives you capacity but not bandwidth, and LLM inference needs bandwidth on every token.

### Ed

How well must I understand CUDA in order to get local inference running?

### Claude

Very little. Writing CUDA, meaning kernels, memory management, or streams, isn't needed at all. The runtimes (Ollama, LM Studio, llama.cpp, ONNX Runtime/Foundry Local) handle all of that. You need to understand CUDA at roughly the level you understand the JDK installation: which versions go together, and how to tell whether it's actually being used.

**What you need to know**

- **Drivers and toolkit are separate.** The GeForce/Studio driver provides the CUDA runtime that applications use. The CUDA Toolkit, with `nvcc`, headers, and libraries, is only needed if you compile something yourself. Most prebuilt runtimes bundle their own CUDA libraries and only require a recent enough driver.
- **Version compatibility.** A runtime built against CUDA 13.x requires a driver new enough to support 13.x. On this platform that means the newer driver builds, since CUDA on Windows on Arm is recent.
- **Checking that the GPU is in use.** `nvidia-smi`, Task Manager's GPU tab, or the runtime's startup log should show the GPU and the number of layers offloaded to it. The most common failure is a silent fallback to the CPU, so learn to spot it.
- **Offload and memory concepts.** These include GPU layers (`-ngl` in llama.cpp), context length and KV cache size, and how quantization levels trade quality for memory. This is the knowledge you'll use most.

**Where more depth helps, and is more likely to be needed on Arm**

If no prebuilt Arm64 build with CUDA support exists for the runtime you want, you'll build llama.cpp yourself. That means installing the CUDA Toolkit for Arm64, running CMake with the CUDA backend enabled (`-DGGML_CUDA=ON`), possibly setting the GPU architecture (Blackwell's compute capability), and working through MSVC/toolchain mismatches. This is build-system work, comparable to fixing a JNI/native build, and you already have that experience from the JNA side of your SDK work. It still isn't CUDA programming.

**Where real CUDA knowledge matters**

Writing custom kernels, profiling with Nsight, tuning memory transfers, or working on the inference engines themselves. None of that is required to run models.

A practical path: install the latest NVIDIA driver, try LM Studio or Ollama, confirm GPU offload in the logs, and only fall back to building llama.cpp if the GPU isn't being used.

### Ed

How much ram does the GPU have?

### Claude

It has no RAM of its own. The N1X uses one pool of 32 GB unified memory that the CPU and GPU share, and the GPU's portion is whatever is reserved from that pool. Since Windows shows 32 GB installed but 16.4 GB usable, about 15.6 GB is being held back from Windows, and most of that is very likely the GPU's reservation. So the practical answer is about 15–16 GB, but that's an estimate from the numbers you posted. You can check the real figure on the machine:

- **Task Manager → Performance → GPU.** Look at "Dedicated GPU memory," which is the reserved carve-out, and "Shared GPU memory," which is extra the GPU can borrow from Windows' side when it needs to.
- **`nvidia-smi`** in a terminal reports total and in-use GPU memory as CUDA sees it, which is the number inference runtimes go by.
- **`dxdiag` → Display tab** lists the same dedicated and shared figures.

If "Shared GPU memory" is large, the GPU may be able to use more than its dedicated share, but borrowed memory takes it away from your apps. On a 32 GB unit, every gigabyte goes to either the GPU or everything else.

---

## Part 2: Which laptop is it, and the memory landscape

### Ed

Can you give me a link to a retailer selling the laptop I actually have?

### Claude

I can't tell which laptop it is from what you've shared. The specs you posted identify the chip (N1X, top tier) and the memory (32 GB), but Acer, ASUS, Dell, HP, Lenovo, MSI, and Microsoft all ship RTX Spark laptops, and several of them offer that configuration with touch and pen support. Windows' "About" page doesn't show the make or model.

To get it, run this in PowerShell on the laptop:

```powershell
Get-CimInstance Win32_ComputerSystem | Select-Object Manufacturer, Model, SystemSKUNumber
```

The SKU number is the most useful part, because it pins down the exact configuration rather than just the model family. Send me the output and I'll find retailers selling that exact configuration, and point out where a 64 GB or 128 GB version of the same machine is sold, which could help with your IT request.

### Ed

Micro-Star International Co., Ltd. To be filled by O.E.M. 2621.1

### Claude

*[Searched the web: MSI RTX Spark N1X laptop; MSI Prestige N16 Flip AI+ 32GB US price]*

It's almost certainly an **MSI Prestige N16 Flip AI+**. It's MSI's only RTX Spark laptop so far: a 16-inch 2-in-1 with a touchscreen and MSI's Nano Pen, sold in 32, 64, and 128 GB configurations, all with the same 20-core CPU / 6,144-core GPU chip you have.

One caveat: "To be filled by O.E.M." means the model field in the firmware was never set. That usually points to an engineering, pre-release, or developer-program unit rather than a retail one. "2621.1" isn't a retail SKU either. So yours may not match a store listing exactly.

**Retail listings for the matching configuration (32 GB / 1 TB):**
- **US:** the base model is SKU C1XMT-082UAY at $3,299.99. I didn't find a US retailer page for it, so search for that SKU at MSI's US store, Newegg, or B&H.
- **UK:** [Scan.co.uk – MSI RTX Spark laptops](https://www.scan.co.uk/shops/siteshop/5879) lists the C1XMT-044UKY at £3,098.99, alongside the 64 GB version at £4,099.99 and the 128 GB version at £6,499.99.

**For your IT request:** in the US, the top configuration, C1XMT-080UAY, has 128 GB of unified memory and a 2 TB SSD for $6,799.99. Pointing to a specific SKU of the same machine is a stronger request than a general ask for "more RAM."

Sources:
- [Notebookcheck – MSI Prestige N16 Flip AI+](https://www.notebookcheck.net/MSI-releases-new-16-inch-laptop-with-128-GB-RAM-1-000-nit-OLED-display-and-20-core-Nvidia-RTX-Spark.1419175.0.html)
- [Mezha – Prestige N16 Flip AI+ US pricing](https://mezha.ua/en/news/msi-prestige-n16-flip-ai-plus-with-rtx-spark-315956/)
- [Scan.co.uk – MSI RTX Spark laptops](https://www.scan.co.uk/shops/siteshop/5879)
- [TweakTown – MSI Prestige N16 Flip AI+](https://www.tweaktown.com/rss/click/news/113982/?c=news-mf)

### Ed

I'm not very good at hardware, but I don't understand this drive toward unified only RAM in consumer PC hardware. What are the forces driving that?

### Claude

Several forces push in the same direction, and AI made the shift happen faster.

**1. Physics: speed requires memory close to the chip**
Memory bandwidth comes from running many wires at very high speed. The farther signals travel, and the more connectors they pass through, the harder it is to keep them clean at those speeds. Socketed DIMMs on long board traces top out well below what soldered LPDDR placed right next to the processor can reach. A wide memory bus with many parallel channels, which is how these chips get 250+ GB/s, is close to impossible with slots. Removing the sockets is what allows the bandwidth.

**2. Power and battery life**
LPDDR ("low power" DDR) uses much less energy than desktop DDR, and short traces cost less power to drive. In a conventional laptop, the CPU and a discrete GPU each have their own memory and copy data between them over PCIe, and every copy uses energy. One shared pool removes the second set of memory chips and the copying. For thin laptops with long battery life, that's a significant gain.

**3. AI changed what the GPU needs**
This is the main factor behind RTX Spark. A discrete laptop GPU has its own VRAM, typically 8–16 GB, fixed and expensive. As we discussed, LLMs are limited by memory capacity, and 16 GB of VRAM caps the model size you can run. Unified memory lets the GPU use a large share of a big pool, up to roughly 100 GB on a 128 GB machine. No consumer discrete GPU offers that much memory. "Run a 70B model on a laptop" is only possible with this architecture.

**4. No copying between CPU and GPU**
With separate memory, data has to be copied across PCIe before the GPU can work on it, and the results copied back. With a unified pool, both processors read the same memory. That's simpler for software and faster for workloads that switch between CPU and GPU, such as ML pipelines, video editing, and games streaming large assets.

**5. Apple showed it works, and phones came first**
Phones have used this design for over a decade, because the system-on-chip approach began there. Apple's M1 in 2020 brought it to laptops and showed that a thin machine with unified memory could outperform traditional designs on efficiency. Qualcomm, AMD (Strix Halo / Ryzen AI Max), Intel (Lunar Lake), and now NVIDIA have followed.

**6. Smaller, simpler, cheaper boards**
Removing DIMM slots, a separate GPU, its VRAM, and the extra power delivery saves board space and parts. That allows thinner designs, bigger batteries, and simpler cooling.

**7. Manufacturers profit from fixed configurations**
Memory you can't upgrade has to be bought at purchase, at the manufacturer's price. Apple's memory upgrade pricing is the well-known example. This isn't the engineering reason, but it does remove any incentive to resist the trend.

#### What you give up
- **Upgradability**, as you found out.
- **The shared pool can be contended.** The CPU and GPU compete for both capacity and bandwidth, which is the 16/16 split on your machine.
- **Peak GPU bandwidth is lower than high-end dedicated cards.** GDDR7 on a desktop RTX card and HBM on datacenter parts are still faster. Unified memory trades peak speed for capacity and efficiency.
- **High cost at large capacities**, since soldered LPDDR at 128 GB is expensive.

#### There's some movement back
**LPCAMM2** is a newer module standard that puts LPDDR on a small replaceable board mounted flat and close to the chip. It's an attempt to keep most of the speed and power benefits while making memory upgradable again. Some business laptops already use it. Whether it can keep up with the very wide, very fast buses on chips like the N1X is an open question, and for now the highest-bandwidth designs remain soldered.

The software comparison would be inlining and fusing everything into one address space. Removing the boundary between components is what makes it fast, and it's also why you can't replace one part.

### Ed

Is there evidence to support the theory that there is a future for LPCAMM2?

### Claude

*[Searched the web: LPCAMM2 adoption laptops 2026; LPCAMM2 future JEDEC LPDDR6 CAMM SOCAMM]*

Yes. There's real evidence for it, but the evidence points to a future in mainstream and business laptops, not in high-bandwidth AI machines like yours.

#### Evidence for

**It's shipping in mainstream products, not only prototypes.**
- Lenovo's ThinkBook 14+ and 16+ (2026) moved from DDR5-5600 SO-DIMMs in the 2025 models to LPDDR5X-8533 through LPCAMM2. That's a faster and still upgradable design in an everyday productivity laptop.
- Dell's Pro 5 series debuted with LPCAMM2 in March 2026.
- Lenovo's redesigned ThinkPad P16s Gen 5 workstation, announced at GTC 2026, uses it as well.

**There are several memory suppliers.** Crucial sells DDR5-8533 LPCAMM2 modules up to 64 GB, Samsung has shown a 96 GB, 9600 MT/s module, and Lenovo is reportedly using modules from the Chinese manufacturer CXMT. Multiple vendors usually means a format is going to stick.

**JEDEC is planning a next generation.** LPDDR5 on LPCAMM2 is specified to peak around 9.2 GT/s, and LPDDR6 is planned to reach 14.4 GT/s on the same module format, an increase of roughly 50%. Standards bodies don't usually plan a second generation for a format they expect to fail.

**Memory prices favor upgradability.** LPDDR5X chip prices rose 89% in Q2 2026. When memory is that expensive, being able to buy a modest configuration now and upgrade later is worth more.

#### Evidence against, or at least limits

**Bus width is the main constraint.** One LPCAMM2 module provides a fairly narrow memory bus. Chips like your N1X, Apple's Max parts, and AMD's Strix Halo get their bandwidth from buses about twice as wide or more. Matching that would take two or more modules, and nobody has shown a clean laptop layout for that yet. This is why the high-bandwidth unified-memory machines are all soldered.

**Adoption is still concentrated at the top of the market.** It's showing up first in premium thin-and-lights, mobile workstations, and creator laptops, while mainstream and budget models still use soldered LPDDR5 or SO-DIMMs. Most consumer laptops don't use it yet.

**The next generation is behind schedule.** LPDDR6 CAMM isn't yet a broadly available retail product; JEDEC published the LPDDR6 chip standard in July 2025, but the module work is still in development.

**AI servers are drawing memory supply away.** The server counterpart, SOCAMM2, is the area with the most momentum. It's an NVIDIA-initiated format, NVIDIA will use SOCAMM2 in its Vera Rubin platform, and JEDEC is actively working on an LPDDR6-based SOCAMM2 standard. The irony is that NVIDIA uses modular LPDDR in its servers but soldered memory in RTX Spark.

#### Summary

LPCAMM2 now has a secure place in business laptops and mobile workstations: Lenovo and Dell are shipping it, multiple memory makers supply it, and JEDEC has a roadmap for it. It is not yet a solution for machines built like yours, where the wide memory bus is the whole point. Whether that changes depends on whether OEMs can fit two modules in a thin laptop, or whether LPDDR6's higher per-pin speed narrows the bandwidth gap enough to make one module sufficient. I'd expect evidence on that around 2027, when LPDDR6 parts reach the market.

Sources:
- [PCVenus – Lenovo ThinkBook 2026 with LPCAMM2](https://pcvenus.com/?p=46029)
- [Notebookcheck – Dell Pro 5 with LPCAMM2](https://www.notebookcheck.net/Dell-Pro-5-debuts-with-LPCAMM2-memory-and-Core-Ultra-X7.1258647.0.html)
- [Notebookcheck – ThinkPad P16s Gen 5](https://www.notebookcheck.net/AMD-CPUs-Nvidia-GPUs-LPCAMM2-Redesigned-Lenovo-ThinkPad-P16s-Gen-5-with-AMD-Ryzen-9-HX-400-announced.1251695.0.html)
- [Notebookcheck – Crucial LPCAMM2 modules](https://www.notebookcheck.net/Crucial-readies-LPCAMM2-DDR5-8533-laptop-RAM-modules-with-up-to-64-GB-capacity.1129092.0.html)
- [TechPowerUp – LPDDR6 LPCAMM2 details](https://techpowerup.com/forums/goto/post?id=5258635)
- [Igor's Lab – JEDEC LPDDR6 and SOCAMM2](https://www.igorslab.de/en/jedec-is-pushing-lpddr6-toward-ai-servers-socamm2-modules-with-up-to-512-gb-are-expected-to-finally-bring-mobile-memory-out-of-the-smartphone-niche/)
- [Geekchamp – LPDDR6 CAMM status](https://geekchamp.com/?p=1058226)
- [Evetech – LPCAMM2 in 2026 laptops](https://evezone.evetech.co.za/quick-bytes/lpcamm2-in-2026-laptops-where-it-s-showing-up)
- [BornCity – LPCAMM2 and DRAM prices](https://borncity.com/news/lpcamm2-standard-laptops-bekommen-austauschbaren-speicher-zurueck/)
- [ComputerBase forum – SOCAMM2 discussion](https://www.computerbase.de/forum/threads/amd-epyc-6th-gen-socamm2-support-kommt-bei-amd-erst-2027-mit-verano.2269697/latest)

### Ed

Is what I have considered a "creator laptop"?

### Claude

Partly, but MSI doesn't market it that way. The term is fuzzy.

"Creator laptop" is a marketing category, not a technical specification. It usually means a machine aimed at photo and video editing, 3D, and design work: a color-accurate high-resolution display, a strong GPU, plenty of memory, and often pen support.

**What fits the label:**
- A 16-inch tandem OLED display, which is a typical creator feature.
- A pen and a 2-in-1 form factor, useful for drawing, photo retouching, and annotation.
- A strong GPU with CUDA support, which matters for video editing and 3D tools.
- NVIDIA itself pitches RTX Spark at creators, gamers, and AI developers.

**What doesn't:**
- MSI puts it in its **Prestige** line, which is the company's premium business and productivity brand. MSI has historically sold a separate **Creator** series for this market.
- 32 GB of shared memory is light for serious creator work. 4K video timelines and large 3D scenes need far more, which is why the 128 GB configurations exist.
- Creative software on Windows on Arm is still uneven. Adobe has native Arm builds of its main apps, but plugins and some tools still run under emulation.

**Bottom line:** the right description is a premium business convertible with creator-class display and GPU hardware. In the LPCAMM2 comparison from my last answer, it falls in the "premium thin-and-light" group more than the "creator" group, and the fact that it's soldered rather than LPCAMM2 is about its wide memory bus, not about which category it belongs to.

---

## Part 3: Synergy on Windows on Arm (F3-3040)

### Ed

Please confirm that synergy-3.9.1-windows-x64 will **NOT** work on this hardware.

### Claude

*[Searched the web: Synergy 3 Windows on Arm ARM64 support Symless]*

I can confirm it's **not supported**. I can't confirm it **won't work**.

**What Symless says:** the Synergy 3 requirements list **Windows 11 (x64)** only. For Windows on Arm, the requirements page says Synergy 3 has no build. Business customers are told to use **Synergy 1**, which does have a Windows on Arm build and comes with a Synergy Business license. Personal Synergy 3 license holders can ask support to build Synergy 3 for Windows on Arm.

**Why that's not the same as "won't work":** Windows 11 on Arm runs x64 programs through the Prism emulator, so an x64 installer will often install and launch. What emulation can't run is x64 kernel-mode drivers. I don't know of Synergy 3 shipping one, so it could get partway. The weak points are in what Synergy does: a background service running as SYSTEM, low-level input hooks, synthesized input, and handling the secure desktop (UAC prompts, the lock screen). Those are where emulation is most likely to cause odd or intermittent problems, and if it breaks, Symless won't support you.

**What I'd do on your MSI:**
1. If your license covers Synergy 1, use its native Windows on Arm build.
2. Otherwise, ask Symless support for the Arm64 build of Synergy 3.
3. Run synergy-3.9.1-windows-x64 under emulation only as a stopgap, and expect problems around UAC and the lock screen.

Sources:
- [Symless – Operating system and hardware requirements](https://support.symless.com/hc/en-us/articles/33562793892497-Operating-system-and-hardware-requirements)

### Ed

I have been using Synergy 3 on my Windows X64 as the "controlling computer". If I install Synergy 1 on this MSI, can I still use Synergy 3 on the controlling computer?

### Claude

*[Searched the web: Symless Synergy 3 server Synergy 1 client compatible]*

No. Symless says they won't work together. Their FAQ, checked 3 October 2026, says Synergy 1 and Synergy 3 are not cross-compatible at the moment, and you need to install the same one on all your computers. The reason they give is that Synergy 3's auto-discovery and configuration feature doesn't exist in Synergy 1. They say they plan to add compatibility later, but there's no date.

Both products share the same input engine, since Synergy 3 runs on top of Synergy 1 as its core. So a manual configuration might be able to link them. But Symless doesn't support that, and I wouldn't count on it.

**Your options:**
1. **Use Synergy 1 on both computers.** This is the supported setup. The x64 machine runs the Synergy 1 server, and the MSI runs Synergy 1's native Windows on Arm build. You lose Synergy 3's auto-discovery and config sync and set things up manually instead. If this is a work setup on a Synergy Business license, this is what Symless recommends, and that license includes both products.
2. **Ask Symless for a Synergy 3 Arm64 build.** On a personal Synergy 3 license, you can ask support to build Synergy 3 for Windows on Arm. Then both machines stay on Synergy 3.
3. **Run the x64 Synergy 3 on the MSI under emulation.** The versions match, but as we discussed, it's unsupported and could be unreliable around UAC prompts and the lock screen.

If you're on a business license, option 1 is the simplest. If it's personal, option 2 keeps your current setup.

Sources:
- [Symless – FAQ](https://support.symless.com/hc/en-us/articles/32643108754449-FAQ)
- [Symless – Synergy 1 is still supported and maintained](https://symless.com/synergy/blog/synergy-1-supported-and-maintained)
- [Symless – Operating system and hardware requirements](https://support.symless.com/hc/en-us/articles/33562793892497-Operating-system-and-hardware-requirements)

### Ed

If I upload the windows-x64 msi to you, can you reverse engineer it and give me the arm-64 version?

### Claude

No. Even if you uploaded it, this wouldn't get you a working Arm64 build.

On the technical side, an MSI is just a package around compiled x64 binaries, and there's no reliable way to turn compiled x64 code into native Arm64 code. Converting it would mean decompiling the whole application into source and rebuilding it, and with an app like Synergy that hooks system input and runs as a service, the result would be much less reliable than what Prism emulation already gives you. Emulation is effectively the automated version of that conversion, and Microsoft has already done it well.

On the licensing side, Synergy 3 is proprietary, and decompiling and rebuilding it to make your own unofficial build would almost certainly break its license terms. I won't do that part even if the technical problems were solvable, especially on a work machine.

Here are the legitimate paths:

- **Ask Symless.** If you have a personal license, they will build Synergy 3 for Windows on Arm on request. That's exactly what you want, and it's free.
- **Build the open-source core yourself.** The Synergy 1 engine is open source, and its upstream project is Deskflow. You can compile it natively for Windows Arm64 from source with the MSVC Arm64 toolchain. I can help you work through that build, which is similar to the native builds you already do. Keep in mind it would talk to a Synergy 1 or Deskflow server, not your Synergy 3 setup, so the compatibility problem doesn't go away.
- **Run the x64 MSI under emulation for now** while you wait to hear back from Symless.

I'd start with the support request. If you'd like, I can draft it, including the details that matter: an MSI Prestige N16 Flip AI+ with an NVIDIA N1X, Windows 11 Enterprise 26H1, and your current Synergy 3 version on the x64 machine.

### Ed

Yes, please draft the support request.

### Claude

**Subject:** Request: Synergy 3 build for Windows on Arm (ARM64)

> Hello Synergy support,
>
> Your Operating system and hardware requirements page says that personal Synergy 3 license holders can request a Synergy 3 build for Windows on Arm. I'd like to request one.
>
> My setup:
>
> - Primary computer (shares keyboard/mouse): Windows 11 x64, running Synergy 3 v3.9.1
> - Secondary computer: MSI Prestige N16 Flip AI+ with NVIDIA RTX Spark N1X (20-core Arm CPU), 32 GB unified memory, Windows 11 Enterprise 26H1 (OS build 28000.2704), ARM64
>
> Since your FAQ says Synergy 1 and Synergy 3 aren't cross-compatible, I'd like to stay on Synergy 3 on both machines rather than move everything to Synergy 1. I'd rather not rely on the x64 build under emulation, given that the background service and input handling run at a low level.
>
> License / account email: [YOUR LICENSE EMAIL]
>
> If there's a beta or test build available, I'm happy to try it and report any problems, especially around UAC prompts and the lock screen.
>
> Thank you,
> Ed

Replace the license email placeholder before sending. Symless only offers this to personal Synergy 3 licenses. If your license is a business one, which is likely if work paid for it, expect them to point you to Synergy 1 on both machines instead.

### Ed

Post the email as a comment to [F3-3040] Ask Symless for arm64 binary (https://edburns.atlassian.net/browse/F3-3040)

### Claude

*[Posted the draft email as comment 21552 on Jira issue F3-3040]*

The draft email is now a comment on F3-3040. The `[YOUR LICENSE EMAIL]` placeholder is still in the comment, so fill it in when you send the actual email.

### Ed

I have sent the support request. Now let us get the workaround in place.

How do I run the existing x64 build under emulation?

### Claude

1. **Install the x64 MSI normally.** Run synergy-3.9.1-windows-x64.msi on the MSI as you would on any PC. You don't need a special mode or wrapper, because Windows 11 on Arm automatically runs x64 programs through the Prism emulator. Because this is a work machine with Windows 11 Enterprise, the install needs admin rights, and an Intune or AppLocker policy could block it. If it's blocked, the error will say so, and that's an IT conversation rather than an emulation problem.
2. **Allow it through the firewall.** When Windows Defender Firewall asks on first launch, allow Synergy on your network type, usually Private or Domain. If the prompt never appears, or corporate policy suppresses it, the secondary computer won't be able to reach the primary. In that case, check Windows Security → Firewall → Allow an app, or ask IT.
3. **Confirm it's running emulated.** Open Task Manager → Details, right-click a column header, and add the Architecture column. The Synergy processes should show x64. This confirms emulation is working, and the same column is useful later for checking whether the native Arm64 build actually replaced it.
4. **Connect it to your primary computer.** In Synergy 3 on the MSI, set it up as a secondary computer and connect to your x64 primary, the same way you'd add any other secondary. Both are on Synergy 3, so auto-discovery should find them if they're on the same network segment. On a corporate network that blocks discovery, enter the primary's IP address manually.
5. **Test the known weak spots.** Check the cases most likely to fail under emulation: typing into a UAC prompt, unlocking the lock screen, waking from sleep, and modifier keys like Ctrl+Alt+Del. Symless has a support article on making Synergy work with UAC prompts. If some of these fail, note them on F3-3040 as evidence for the Arm64 build request.
6. **Tune emulation if needed.** If you see glitches or crashes, find the Synergy executables in the install folder, right-click one → Properties → Compatibility, and open the Windows on Arm emulation settings. You can adjust Prism's compatibility options there for that app. Change one setting at a time and retest, since the defaults are usually best.

The simple answer is to just install it. Windows on Arm emulates x64 automatically, and the steps above mostly cover the work-machine issues and how to check that it's actually working. If something in step 5 breaks, send me the symptom and we'll narrow it down.

---

## Part 4: Windows activation

### Ed

About that "work machine with Windows 11 Enterprise". Yes, this is a work machine. But I still have the "Activate Windows" thing.

Let's focus on getting past that first.

### Claude

On a work-issued Windows Enterprise machine, activation almost always comes from your organization's licensing, not a key you buy. It's usually one of two mechanisms:

- **KMS:** the machine activates against your company's key management server, which it can only reach on the corporate network or over VPN.
- **Subscription activation:** signing in with a work account that has a Windows Enterprise E3/E5 license assigned activates Enterprise automatically, provided the device is joined to Entra ID.

The "To be filled by O.E.M." firmware is a hint here. If this is a pre-release or developer-program unit, it may have no OEM key embedded in firmware, so Windows can only activate through one of the two paths above.

**Step 1: get the actual error.** Go to **Settings → System → Activation** and expand the activation state. Note the error code shown, for example 0xC004F074, which means the KMS server can't be reached. Then, in an admin terminal, run:

```powershell
slmgr /dlv
```

This opens a dialog showing the license channel (VOLUME_KMSCLIENT, OEM, Retail, and so on) and the current status. It shows only a partial product key, so it's safe to share.

**Step 2: try the quick fixes.**
1. Connect to the corporate network or VPN, then run `slmgr /ato` to force an activation attempt.
2. Check **Settings → Accounts → Access work or school** to confirm you're signed in with your work account and the device shows as connected to your organization.
3. Restart. Subscription activation sometimes needs a restart after first sign-in or after the license is assigned.

**If those don't work, it's an IT ticket.** A license that was never assigned, or a device that was never enrolled, can only be fixed on the company's side. Include the error code and the `slmgr /dlv` output in the ticket.

Send me the error code and the license channel from `slmgr /dlv`, and I'll tell you which of these applies.

### Ed

Let's switch to one-step-at-a-time mode. Restate step 1 and only step 1. I'll do it and share the result. We'll continue like that.

### Claude

**Step 1:** Open **Settings → System → Activation**, expand **Activation state**, and tell me exactly what it says, including any error code (it'll look like `0xC004F074`).

### Ed

*[Screenshot: Settings → System main page. Device name WIN-A5LS2VOQT67, model "To be filled by O.E.M.", Windows Update "Attention needed", banner "Windows isn't activated. Activate now".]*

### Claude

That's the main System page. The banner confirms Windows isn't activated, but the error code is on the next screen.

**Step 1 (continued):** Click **Activate now** in that banner. On the Activation page that opens, expand **Activation state** and send me a screenshot of it.

### Ed

*[Screenshot: Settings → System → Activation. Windows 11 Enterprise. Activation state: Not active. "Windows reported that no product key was found on your device. Error code: 0xC004F213". Subscription: Active.]*

### Claude

This screen explains most of it:

- **Error 0xC004F213, "no product key was found on your device."** No Windows key is embedded in the laptop's firmware. That fits the "To be filled by O.E.M." firmware we saw earlier, which suggests a pre-release or developer unit that never had a key installed.
- **Subscription: Active.** Your work Enterprise subscription is assigned and working.

Here's why you see both. Subscription activation doesn't activate Windows from nothing. It upgrades an already-activated Windows Pro base license to Enterprise. Your Enterprise subscription is in place, but there's no activated base license under it, so Windows reports "Not active."

**Step 2:** Expand the **Subscription** section (the arrow on the right) and send me a screenshot of what it shows.

### Ed

*[Screenshot: same Activation page with Subscription expanded: "Windows 11 Enterprise subscription is active".]*

### Claude

That confirms it: the Enterprise subscription is active, but there's no activated base license underneath it.

**Step 3:** Open **Terminal (Admin)** (right-click Start → Terminal (Admin)), run:

```powershell
slmgr /dlv
```

and send me a screenshot of the dialog that pops up. The line I'm looking for is **Description**, which shows the license channel, for example `VOLUME_KMSCLIENT` or `OEM`. That tells us whether this can be fixed by connecting to the corporate network or whether it needs an IT ticket.

### Ed

I opened Windows PowerShell as administrator and see this:

```
Windows PowerShell
Copyright (C) Microsoft Corporation. All rights reserved.

. : File C:\Users\edburns\OneDrive - Microsoft\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1 cannot be
loaded because running scripts is disabled on this system. For more information, see about_Execution_Policies at
https:/go.microsoft.com/fwlink/?LinkID=135170.
At line:1 char:3
+ . 'C:\Users\edburns\OneDrive - Microsoft\Documents\WindowsPowerShell\ ...
+   ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : SecurityError: (:) [], PSSecurityException
    + FullyQualifiedErrorId : UnauthorizedAccess
```

### Claude

That error is harmless. PowerShell skipped loading your profile script because the execution policy blocks it. The prompt still works, and `slmgr` isn't a PowerShell script, so the policy doesn't affect it. We can come back to the profile issue later if you want.

**Step 3 (continued):** At that same prompt, run:

```powershell
slmgr /dlv
```

and send me a screenshot of the dialog that opens.

### Ed

*[Screenshot: Windows Script Host dialog from `slmgr /dlv`:]*

```
Software licensing service version: 10.0.28000.3231
Name: Windows(R), Professional edition
Description: Windows(R) Operating System, OEM_DM channel
Product Key Channel: OEM:DM
Partial Product Key: WFG6P
License Status: Notification
Notification Reason: 0xC004F034.
Subscription edition: Windows 11 Enterprise
Subscription type: User based subscription
Subscription status: Active
Subscription expiry: Unknown
```

### Claude

This explains the problem.

- **Name: Windows Professional, OEM_DM channel.** The base license is Pro with an OEM "digital marker" channel. That channel expects a key embedded in the laptop's firmware by the manufacturer.
- **0xC004F213 (earlier): no key found in firmware.** MSI never embedded one, which fits the "To be filled by O.E.M." firmware we saw.
- **License Status: Notification, 0xC004F034.** The activation server rejected the key that's installed. It's very likely a generic placeholder key, which can't activate.
- **Subscription: Windows 11 Enterprise, user-based, Active.** Your work license is fine. It just has no activated Pro license to upgrade.

So nothing on your end, like a VPN connection, a reboot, or the troubleshooter, will fix this. The device needs a valid base license, and only IT can supply one, usually through a MAK/KMS key, a reimage, or for a pre-release unit, whoever issued it to you.

**Step 4:** Open an IT ticket. Include:
- Device: MSI Prestige N16 Flip AI+ (NVIDIA N1X, ARM64), firmware model "To be filled by O.E.M." (likely a pre-release unit)
- Activation error 0xC004F213: no product key found in firmware
- `slmgr /dlv`: Windows Pro, OEM_DM channel, License Status Notification, 0xC004F034
- Windows 11 Enterprise user-based subscription: Active
- Request: a valid base license or activation method for this device

Tell me when it's filed, or what IT replies, and we'll continue.

### Ed

In what ways am I hobbled by the "Activate Windows" state?

### Claude

Not much. An unactivated Windows 11 keeps nearly all its functionality. The restrictions are mostly cosmetic:

**What you lose:**
- **Personalization in Settings.** Wallpaper, accent colors, themes, lock screen, and Start and taskbar personalization are grayed out. You can still set a wallpaper by right-clicking an image in File Explorer.
- **The watermark.** "Activate Windows" stays in the bottom-right corner of the screen.
- **Reminders.** You'll get periodic notifications and Settings banners asking you to activate.

**What keeps working:**
- Apps, development tools, CUDA, WSL, and everything else you'd normally run.
- Windows Update, including security updates.
- Microsoft 365, Teams, OneDrive, and your work sign-in. Those are licensed separately.
- Enterprise features that come with your active subscription. The device already reports Windows 11 Enterprise.
- There's no shutdown or time limit. Windows doesn't stop working after a grace period.

**One thing I can't predict: your company's compliance policies.** Intune or Conditional Access could be set to treat an unactivated device as non-compliant, which could block access to some corporate resources. Microsoft's defaults don't do this, but your IT department might have configured it. If you ever get blocked from email or SharePoint on this machine, activation is a likely cause.

For the Synergy workaround and everything we've discussed about local models, activation doesn't affect you. You can keep working while the IT ticket is open.

---

## Part 5: Running Qwen3.6 27B locally (F3-3045)

### Ed

Fetch this JIRA issue comment https://edburns.atlassian.net/browse/F3-3045?focusedCommentId=21554

I am chatting with John Davies, an old pal who happens to be a leading expert on local models.

The key text from him is: " 32GB will run the 27B just fine"

I assume 27B means 27 billion parameters, is that correct?

### Claude

*[Fetched F3-3045 and its comment 21554, a WhatsApp exchange between Ed and John Davies from 10/21. Key lines from John: "32GB will run the 27B just fine" and "Run it in 4-bit and you'll get a nice 256k context and some concurrency".]*

Yes. "27B" means 27 billion parameters, the learned weights inside the model. "The 27B" in John's message refers to a specific model he has in mind, probably one of the popular 27B open models such as Gemma 4 27B or a Qwen 27B. It's worth asking him which one, because the answer affects the next part.

His full advice in that thread was to run it in 4-bit, which he said would give you a 256k context and some concurrency. That's more optimistic than what I told you earlier, when I called dense 27–32B models "possible but tight" on this machine. There are two reasons he's probably right and my estimate was too conservative:

- **Memory split.** I assumed the GPU is limited to about 16 GB, based on the "16.4 GB usable" figure. We never confirmed that in Task Manager. If the GPU can borrow from the shared pool dynamically, it has more room than I assumed.
- **Model design.** Newer 27B models use attention designs, such as sliding-window or hybrid linear attention, that keep the context memory (the KV cache) much smaller than in older models. That's how a 256k context can fit next to roughly 14–16 GB of 4-bit weights. Quantizing the KV cache helps further.

The size math: 27 billion parameters × 4 bits ≈ 13.5 GB for the weights, plus some overhead. That fits in 32 GB of unified memory, though it doesn't leave much room for anything else running at the same time.

He's the expert and has likely run exactly this setup, so I'd follow his recipe. Two things to ask him: which 27B model, and which runtime he uses. On Windows on Arm, the runtime is the part most likely to cause trouble.

### Ed

John is a very busy guy. I must be very sparing with what I ask him.

Let's build a plan with the highest odds of success and if we get stuck we can ask for help.

I have installed absolutely nothing on this machine related to running local models. Let's go step-by-step. Take me through what I need to install to get the best-odds 27B model working. Include validation steps.

### Claude

*[Searched the web: RTX Spark Windows on Arm Ollama LM Studio CUDA support; Gemma 4 27B 4-bit 256k context RTX Spark]*

The model is almost certainly **Qwen3.6 27B**. Gemma 4 doesn't come in a 27B size; it ships as E2B, E4B, 26B, and 31B. Qwen3.6 27B fits everything John said: at 4-bit it needs about 19 GB of total memory, and it supports up to 256K context. NVIDIA also lists Qwen3.6 27B as its recommended agent-ready model for RTX machines.

**Plan (one step at a time, validating at each step):**
1. Check the GPU driver and how much memory the GPU can actually use.
2. Install Ollama (native ARM64 build).
3. Confirm Ollama sees the GPU.
4. Run a small test model to prove the pipeline works end to end.
5. Pull Qwen3.6 27B at 4-bit and run it.
6. Confirm it's running on the GPU and measure speed.
7. Raise the context length step by step toward John's 256K.

Why Ollama: NVIDIA's own RTX Spark porting page links a Windows ARM64 build of Ollama, and NVIDIA announced RTX Spark support in Ollama, llama.cpp, vLLM, Unsloth, and LM Studio on October 13. Ollama is the simplest of these and fixes the most settings for you. Step 4 uses a small model so that if anything fails there, we know the problem is the setup and not the 27B model's memory needs.

Before you start, make sure you have **at least 100 GB of free disk space**. GGUF files for 27B models are tens of gigabytes each.

**Step 1:** In a terminal, run:

```powershell
nvidia-smi
```

Send me the output. I'm checking three things: that the driver is installed and sees the GPU, the driver and CUDA versions, and the total memory figure. The memory number tells us how much of the 32 GB the GPU can use, which is the question we left open earlier.

Sources:
- [NVIDIA – OpenClaw agent-ready models](https://build.nvidia.com/rtx/openclaw/agent-ready-models.md)
- [Unsloth – MTP models guide (Qwen3.6 memory requirements)](https://unsloth.ai/docs/models/mtp.md)
- [NVIDIA – Port your Windows app to RTX Spark](https://developer.nvidia.com/topics/ai/local-ai/port-apps.md)
- [Tech Insider – Run an LLM locally on RTX Spark](https://tech-insider.org/?p=52961)
- [NVIDIA Blog – Gemma 4 on RTX and Spark](https://blogs.nvidia.com/blog/rtx-ai-garage-open-models-google-gemma-4/)

### Ed

Ah, now back in the terminal. Let's fix this thing:

```
. : File C:\Users\edburns\OneDrive - Microsoft\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1 cannot be
loaded because running scripts is disabled on this system. For more information, see about_Execution_Policies at
https:/go.microsoft.com/fwlink/?LinkID=135170.
At line:1 char:3
+ . 'C:\Users\edburns\OneDrive - Microsoft\Documents\WindowsPowerShell\ ...
+   ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : SecurityError: (:) [], PSSecurityException
    + FullyQualifiedErrorId : UnauthorizedAccess
```

### Claude

A quick detour, then back to `nvidia-smi`.

Your PowerShell profile lives in OneDrive, so it synced to this new machine. Windows on a fresh install defaults to blocking all scripts, which is why it won't load. The usual fix is to allow local scripts for your user account only. Before changing anything, check whether your company's policy controls this setting.

**Step 1:** Run:

```powershell
Get-ExecutionPolicy -List
```

and send me the output. If the **MachinePolicy** or **UserPolicy** row shows anything other than `Undefined`, IT is enforcing the setting through Group Policy, and changing it yourself won't work. If both say `Undefined`, a single command will fix it.

### Ed

```
PS C:\Windows\system32> Get-ExecutionPolicy -List

        Scope ExecutionPolicy
        ----- ---------------
MachinePolicy       Undefined
   UserPolicy       Undefined
      Process       Undefined
  CurrentUser       Undefined
 LocalMachine       Undefined
```

### Claude

No Group Policy is enforcing anything. Every scope is `Undefined`, so Windows falls back to its default, `Restricted`, which blocks all scripts, including your profile.

**Step 2:** Run:

```powershell
Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned
```

Answer **Y** if it asks for confirmation. `RemoteSigned` lets your own local scripts run, while scripts downloaded from the internet still need a valid signature. `CurrentUser` limits the change to your account.

**To check it worked:** close PowerShell, open a new window, and tell me whether the profile error is gone.

### Ed

The profile error is gone.

### Claude

Good, the profile loads now. Back to the local model plan.

**Step 1 (local models):** Run:

```powershell
nvidia-smi
```

and send me the output.

### Ed

```
PS C:\Windows\system32> nvidia-smi
Sat Nov 21 06:33:29 2026
+-----------------------------------------------------------------------------------------+
| NVIDIA-SMI 616.62                 KMD Version: 616.62        CUDA UMD Version: 13.4     |
+-----------------------------------------+------------------------+----------------------+
| GPU  Name                  Driver-Model | Bus-Id          Disp.A | Volatile Uncorr. ECC |
| Fan  Temp   Perf          Pwr:Usage/Cap |           Memory-Usage | GPU-Util  Compute M. |
|                                         |                        |               MIG M. |
|=========================================+========================+======================|
|   0  NVIDIA RTX Spark N1X (61...  WDDM  |   0000000F:01:00.0  On |                  N/A |
| N/A   42C    P8              1W /  N/A  |    1013MiB /  14784MiB |      0%      Default |
|                                         |                        |                  N/A |
+-----------------------------------------+------------------------+----------------------+
|   1  NVIDIA NPU                   MCDM  |   N/A              Off |                  N/A |
| N/A   44C  N/A               1W /  N/A  | Not Supported          |      0%          N/A |
|                                         |                        |             Disabled |
+-----------------------------------------+------------------------+----------------------+
```

*(Process list omitted: Windows shell, Edge, Terminal, and similar desktop processes.)*

### Claude

Here's what the output shows:

- **Driver 616.62 with CUDA 13.4.** That's current, and 13.4 is the version that added CUDA support for Windows on Arm.
- **The GPU is recognized:** `NVIDIA RTX Spark N1X`, idle at 1 W. There's also a separate NPU listed, but we won't use it.
- **GPU memory: 14,784 MiB, about 14.4 GiB.** This answers the open question. The 32 GB is split roughly 16.4 GB for Windows and 14.4 GB for the GPU. About 1 GB of the GPU share is already used by the desktop.

That memory figure matters. Qwen3.6 27B at 4-bit needs about 19 GB, so **it won't fit entirely on the GPU** as configured. It will still run: Ollama automatically puts as many layers on the GPU as fit and runs the rest on the CPU. Because this is unified memory, that split costs less than it would on a discrete-GPU laptop. Expect it to be slower than John's setup, and large contexts will be limited. We'll measure the actual speed in step 6. If it's too slow, there are two options I'd look into before asking John: an MSI firmware setting that gives the GPU a larger share, and Qwen3.6 35B-A3B, an MoE model that's much more forgiving when split across CPU and GPU.

**Step 2:** Install Ollama's native Windows ARM64 build. NVIDIA's RTX Spark porting page links the release: [Ollama v0.32.3 on GitHub](https://github.com/ollama/ollama/releases/tag/v0.32.3). On that page, download the Windows **ARM64** installer, and make sure it isn't the amd64 one. Run it, then tell me the exact filename you installed.

Sources:
- [NVIDIA – Port your Windows app to RTX Spark](https://developer.nvidia.com/topics/ai/local-ai/port-apps.md)
- [Unsloth – MTP models guide (Qwen3.6 memory requirements)](https://unsloth.ai/docs/models/mtp.md)

### Ed

This one looks right: https://github.com/ollama/ollama/releases/download/v0.32.3/ollama-windows-arm64.zip

### Claude

That's the native ARM64 build, but it's the standalone version: a zip containing the `ollama` executable and its libraries, without the installer, tray app, or auto-start. That's fine for our purposes, and it's easier to see what's running. You'll just set it up yourself.

**Step 2:** Download the zip, extract it to a folder of your choice (for example `C:\Users\edburns\ollama`), then in PowerShell run:

```powershell
cd C:\Users\edburns\ollama
.\ollama.exe --version
```

Send me the output. A warning that it "could not connect to a running Ollama instance" is expected at this point, since we haven't started the server yet. I'm only checking that the executable runs and reports version 0.32.3.

### Ed

```
PS C:\Users\edburns\Downloads\ollama-windows-arm64> .\ollama.exe --version
Warning: could not connect to a running Ollama instance
Warning: client version is 0.32.3
```

### Claude

That's the expected result: the executable runs and reports version 0.32.3. Running it from Downloads is fine for now, and we can move it somewhere permanent and add it to PATH once everything works.

**Step 3:** Open a **second** PowerShell window, which will stay open as the server, and run:

```powershell
cd C:\Users\edburns\Downloads\ollama-windows-arm64
.\ollama.exe serve
```

It will print startup logs and then keep running. Look for a line containing `inference compute` and send me that line, along with any lines that mention `cuda`, `gpu`, or errors. That tells us whether Ollama found the GPU through CUDA or fell back to the CPU.

### Ed

*(Server startup log; key lines shown. A generated SSH public key line is omitted.)*

```
PowerShell 7.6.9
PS C:\Users\edburns\Downloads\ollama-windows-arm64> .\ollama.exe serve
Couldn't find 'C:\Users\edburns\.ollama\id_ed25519'. Generating new private key.
...
msg="server config" env="map[... OLLAMA_CONTEXT_LENGTH:0 ... OLLAMA_FLASH_ATTENTION:false ... OLLAMA_KV_CACHE_TYPE: ... OLLAMA_NUM_PARALLEL:1 ... OLLAMA_VULKAN:true ...]"
msg="Listening on 127.0.0.1:11434 (version 0.32.3)"
msg="discovering available GPUs..."
msg="inference compute" id=0 filter_id=0 library=CUDA compute=12.1 name=CUDA0 description="NVIDIA RTX Spark N1X (6144-core Blackwell RTX GPU)" libdirs=ollama,cuda_v13 driver=13.4 pci_id=000f:01:00.0 type=iGPU total="21.9 GiB" available="21.7 GiB"
msg="vram-based default context" total_vram="21.9 GiB" default_num_ctx=4096
```

### Claude

This is good news:

- **`library=CUDA`, `compute=12.1`:** Ollama found the GPU through CUDA 13 (`cuda_v13`), not Vulkan or the CPU. That's the native path we wanted.
- **`total="21.9 GiB" available="21.7 GiB"`:** Ollama sees about 21.9 GiB available to the GPU, not the 14.4 GiB `nvidia-smi` reported. Because Ollama recognizes this as an integrated GPU (`type=iGPU`), it counts the shared memory the GPU can borrow on top of the reserved portion. A 27B model at about 19 GB **may fit on the GPU entirely**, with a moderate context length. That's much closer to what John said.
- **`default_num_ctx=4096`:** a small default context. We'll raise it later.

The public key printed at the top is an identity Ollama generates for itself. It's not something you need to act on.

**Step 4:** Test with a small model. Leave the server window running. In your **first** PowerShell window, run:

```powershell
.\ollama.exe run llama3.2:1b --verbose
```

It will download about 1.3 GB and then show a `>>>` prompt. Type something like `Explain unified memory in two sentences.` After it answers, the `--verbose` flag prints timing stats. Send me the **eval rate** line, then type `/bye` to exit.

### Ed

```
total duration:       621.0834ms
load duration:        168.9967ms
prompt eval count:    33 token(s)
prompt eval duration: 28.541ms
prompt eval rate:     1156.23 tokens/s
eval count:           56 token(s)
eval duration:        413.43ms
eval rate:            135.45 tokens/s
```

### Claude

135 tokens/s on a 1B model means it's running on the GPU. A CPU-only run would be a fraction of that. Prompt processing at about 1,150 tokens/s also looks healthy. The full setup works: driver, CUDA, Ollama, and model download.

**Step 5:** Download the 27B model, the Ollama tag NVIDIA lists for Qwen3.6 27B. It's a large download, roughly 17–19 GB:

```powershell
.\ollama.exe pull qwen3.6:27b
```

When it finishes, run:

```powershell
.\ollama.exe show qwen3.6:27b
```

and send me the output. I'm checking the **quantization**, which should be a 4-bit type like `Q4_K_M`, and the **context length** the model supports.

Sources:
- [NVIDIA – OpenClaw agent-ready models](https://build.nvidia.com/rtx/openclaw/agent-ready-models.md)

### Ed

How do I get out of the `>>>` prompt with the current model?

### Claude

Type `/bye` and press Enter. Ctrl+D also works.

### Ed

Here is the `show` output. Tell me why you think what you think about it:

```
PS C:\Users\edburns\Downloads\ollama-windows-arm64> .\ollama.exe show qwen3.6:27b
  Model
    architecture        qwen35
    parameters          27.3B
    context length      262144
    embedding length    5120
    quantization        Q4_K_M
    requires            0.30.0

  Capabilities
    completion
    vision
    tools
    thinking

  Projector
    architecture        clip
    parameters          460.73M
    embedding length    1152
    dimensions          5120

  Parameters
    top_k                20
    top_p                0.95
    draft_num_predict    3
    min_p                0
    presence_penalty     0
    repeat_penalty       1
    temperature          1

  License
    Apache License
    Version 2.0, January 2004
    ...
```

### Claude

The model you downloaded matches what John described. Here's my reasoning for each part.

**Model section**
- **`parameters 27.3B`:** This is the 27B model he meant.
- **`context length 262144`:** That's exactly 256K (2¹⁸), the "nice 256k context" in his message. It's the maximum the model supports, not what you'll get by default; Ollama starts you at the 4096 we saw in the server log.
- **`quantization Q4_K_M`:** This is his "run it in 4-bit." Q4_K_M is llama.cpp's medium 4-bit "k-quant." It averages slightly under 5 bits per weight, because it keeps some sensitive tensors at higher precision. So 27.3B × ~4.8 bits ≈ **16.5 GB of weights**. That fits within the 21.7 GiB Ollama reported as available, leaving about 4–5 GB for the context cache and overhead.
- **`architecture qwen35`:** Qwen3.6 reuses the Qwen3.5 architecture, which mixes standard attention layers with linear-attention layers, as I understand it. Linear-attention layers don't need a cache that grows with context length, so the memory cost of long context is much smaller than in a conventional 27B model. That's most likely how John can claim 256K context on 32 GB. I'm reasoning from the architecture here rather than from a measurement on your machine, and step 7 will test it.
- **`requires 0.30.0`:** This is the minimum Ollama version. You have 0.32.3, so you're fine.

**Capabilities**
- **`tools`:** It supports function calling, which matters if you connect it to agents or your Copilot SDK work.
- **`thinking`:** It can reason step by step before answering. Responses get better but slower and longer, and you can turn thinking off when you want speed.
- **`vision`**, together with the **Projector** section: there's a 460M-parameter image encoder bundled, so you can give it images. It costs a little extra memory, roughly 0.5–1 GB.

**Parameters**
- **`temperature 1`, `top_p 0.95`, `top_k 20`, `min_p 0`:** These are Qwen's recommended sampling settings, and they match the values Unsloth uses in its Qwen3.6 examples. The model was tuned for these, so leave them alone.
- **`draft_num_predict 3`:** This one I'm less sure about. It looks like speculative decoding, where the model guesses 3 tokens ahead and checks them in one pass. Qwen3.6 was trained with multi-token prediction for exactly this purpose. If that's what's happening, you should see faster output than a plain 27B model would give.

**License: Apache 2.0.** It's permissive, so there's no problem using it for work.

**Step 6:** Run it and measure:

```powershell
.\ollama.exe run qwen3.6:27b --verbose
```

Loading 16+ GB takes a moment the first time. Ask it something short, send me the **eval rate** line, then type `/bye` and immediately run:

```powershell
.\ollama.exe ps
```

The **PROCESSOR** column in the `ps` output is the key check. `100% GPU` means it all fit. Something like `20%/80% CPU/GPU` means part of it spilled to the CPU.

Sources:
- [Unsloth – MTP models guide](https://unsloth.ai/docs/models/mtp.md)

### Ed

What is Unsloth ?

### Claude

Unsloth is a small company and open-source project, started by the brothers Daniel and Michael Han, that's become a central part of the local-model community. They're known for three things:

- **Fine-tuning.** Their original product is an open-source library that makes fine-tuning LLMs much faster and less memory-hungry, so you can adapt a model to your own data on one consumer GPU.
- **Quantized models.** They publish 4-bit, 8-bit, and other quantized versions of popular open models on Hugging Face, usually on release day. Their "Dynamic" quants (the `UD-` prefix, like the `UD-Q4_K_XL` in their Qwen3.6 example) keep sensitive layers at higher precision, so quality holds up better at a given size.
- **Documentation.** Their guides list memory requirements, recommended settings, and working commands for each model. That's why I cited them: it's the most complete practical reference for running Qwen3.6.

They also make Unsloth Studio, a graphical app for running and fine-tuning models. NVIDIA mentions it alongside Ollama and llama.cpp as a supported path.

You don't need Unsloth for what we're doing. The Ollama model you pulled is Ollama's own Q4_K_M build. If you later want to try their Dynamic quants, you'd load them through llama.cpp or Ollama.

When you're ready, step 6 is next: run the model with `--verbose`, then `ollama ps`.

### Ed

Here is the sample query and response:

```
PS C:\Users\edburns\Downloads\ollama-windows-arm64> .\ollama.exe run qwen3.6:27b --verbose
>>> Explain unified memory in two sentences.
Thinking...
[... about 430 tokens of step-by-step reasoning: analyze input, define unified memory, draft two sentences, review against constraints, refine ...]
...done thinking.

Unified memory is a system architecture that merges traditionally separate CPU and GPU memory into a single,
shared pool accessible by both processors. By eliminating the need for manual data transfers between distinct
memory spaces, it simplifies software development while boosting performance and overall memory efficiency.

total duration:       17.7419834s
load duration:        300.8217ms
prompt eval count:    18 token(s)
prompt eval duration: 397.628ms
prompt eval rate:     45.27 tokens/s
eval count:           489 token(s)
eval duration:        16.95131s
eval rate:            28.85 tokens/s
```

### Claude

That result is excellent. **28.85 tokens/s** is fast for a 27B model on a laptop. It reads faster than most people do, so it's comfortable for interactive use.

There's also evidence in the numbers that the speculative decoding I wasn't sure about is working. Generating each token normally means reading all ~16.5 GB of weights, and at this chip's memory bandwidth of roughly 250–300 GB/s, that caps a plain 27B model at around 15–18 tokens/s. Getting 28.85 means each read of the weights produced more than one token, which fits the `draft_num_predict 3` multi-token prediction. It's also a sign the model is running from fast unified memory on the GPU path, not crawling on the CPU.

A few smaller points:
- **The thinking was 80–90% of the output.** Of the 489 tokens, most were reasoning and only about 60 were the answer. That's why it took 17 seconds. For quick questions you can turn thinking off with `/set nothink` at the `>>>` prompt (`/set think` turns it back on).
- **Ignore the prompt eval rate of 45 tokens/s.** With an 18-token prompt it's mostly fixed overhead. We'll get a real measurement in step 7 with a long prompt.
- **The answer is accurate, and it held to two sentences.**

**Step 6 (continued):** If you're still at the `>>>` prompt, type `/bye`, then run:

```powershell
.\ollama.exe ps
```

and send me the output. The PROCESSOR column will show whether the model fit entirely on the GPU, which determines how far we can push context in step 7.

### Ed

```
PS C:\Users\edburns\Downloads\ollama-windows-arm64> .\ollama.exe ps
NAME           ID              SIZE     PROCESSOR    CONTEXT    UNTIL
qwen3.6:27b    bcbdbd4bcf86    17 GB    100% GPU     4096       4 minutes from now
```

### Claude

**`100% GPU`** means the whole model is on the GPU, with no CPU spillover. At the current 4K context it takes **17 GB** of the ~21.7 GiB Ollama has available, which leaves about 4–5 GB for a larger context.

That margin is the limit for step 7. How far context can grow before it spills to the CPU depends on how small Qwen3.6's per-token cache really is, which we'll find out by measuring. Doubling at each step keeps this safe.

**Step 7a:** Start the model again and set a 32K context for the session:

```powershell
.\ollama.exe run qwen3.6:27b --verbose
```

At the `>>>` prompt, type:

```
/set parameter num_ctx 32768
```

then ask any short question so the model reloads with the new size. Type `/bye`, then run:

```powershell
.\ollama.exe ps
```

Send me the `ps` line. I'm looking at how much the **SIZE** grew from 17 GB going from 4K to 32K context, and whether PROCESSOR still says `100% GPU`. That growth tells us the memory cost per token of context, so we can calculate the maximum you can use instead of guessing.

### Ed

*(Attached run output, condensed.)*

```
>>> /set parameter num_ctx 32768
Set parameter 'num_ctx' to '32768'
>>> Explain unified memory in two sentences.
Thinking...
[... long reasoning trace that repeatedly re-checks "exactly two sentences? Yes" ...]
...done thinking.

Unified memory is a computing architecture where the CPU and GPU share a single, accessible memory space instead
of maintaining separate, isolated pools. This design eliminates manual data transfers between components, allowing
applications to dynamically allocate resources and seamlessly handle workloads that exceed a single device's local
capacity.

total duration:       1m3.2492047s
load duration:        25.7487445s
prompt eval count:    18 token(s)
prompt eval duration: 326.776ms
prompt eval rate:     55.08 tokens/s
eval count:           1107 token(s)
eval duration:        37.157787s
eval rate:            29.79 tokens/s
```

*(The `ps` code block in this message came through empty.)*

### Claude

The run worked. Speed held at **29.79 tokens/s** with a 32K context, about the same as at 4K, which is a good sign the model is still fully on the GPU. The 25.7-second load time was Ollama reloading the model to allocate the larger context.

The second code block in your message came through empty, so I don't have the `ps` output. Please run it again:

```powershell
.\ollama.exe ps
```

If more than 5 minutes have passed since the run, the model will have unloaded and `ps` will show nothing. In that case, rerun the model, set `/set parameter num_ctx 32768` again, ask a one-word question, type `/bye`, and run `ps` right away.

One more thing from this run: the thinking went in circles, checking "exactly two sentences? Yes" over and over, and used 1,107 tokens on a trivial question. Qwen's thinking mode sometimes does this. It's another reason to use `/set nothink` for simple questions.

### Ed

```
PS C:\Users\edburns\Downloads\ollama-windows-arm64> .\ollama.exe ps
NAME           ID              SIZE     PROCESSOR    CONTEXT    UNTIL
qwen3.6:27b    bcbdbd4bcf86    17 GB    100% GPU     32768      4 minutes from now
```

### Claude

**SIZE is still 17 GB, and PROCESSOR still says 100% GPU, at 8× the context.** Going from 4K to 32K added less than the rounding in that column, so under about half a gigabyte for 28K extra tokens.

That confirms the architecture point from earlier: most of Qwen3.6's layers use linear attention, which doesn't keep a cache that grows with context, so long contexts cost very little memory. It's how John's 256K claim works on a 32 GB machine.

So we can stop doubling and try the full context directly. If it doesn't fit, `ps` will show it spilling to the CPU and nothing will break.

**Step 7b:** Same routine as before, with the maximum context:

```powershell
.\ollama.exe run qwen3.6:27b --verbose
```

At the `>>>` prompt:

```
/set nothink
/set parameter num_ctx 262144
```

Ask a short question, note the **eval rate**, type `/bye`, then run `.\ollama.exe ps` right away. Send me both the eval rate and the `ps` line.

I added `/set nothink` so the test is quick and doesn't produce another long loop of thinking text.

> *Note added in review: the "under half a gigabyte" estimate above turned out to be wrong; see the correction a few turns below.*

### Ed

This is taking a while:

```
... /set parameter num_ctx 262144
Set parameter 'num_ctx' to '262144'
```

### Claude

It's probably waiting for you. `/set parameter` only records the setting. Nothing reloads until you send a question, so the delay you're seeing is most likely Ollama waiting for input.

One detail: the `...` prompt (instead of `>>>`) means Ollama thinks you're in the middle of a multi-line entry. Press **Enter** once or twice until `>>>` comes back, then type your short question.

If you've already sent a question and it's sitting there, that's the reload at 256K context. The last reload took about 25 seconds, and this one allocates a larger cache, so give it a minute or two. If it goes past about 3 minutes, check the **server window**, since any memory or loading errors will appear there instead of in this one.

### Ed

And then it crashed:

```
... /set parameter num_ctx 262144
Set parameter 'num_ctx' to '262144'
Error: 500 Internal Server Error: llama-server startup failed after projector CPU offload retry: llama-server reported out-of-memory during startup: cudaMalloc failed: out of memory
alloc_tensor_range: failed to allocate CUDA0 buffer of size 8589934592
llama_init_from_model: failed to initialize the context: failed to allocate buffer for kv cache
```

### Claude

This crash tells us exactly how much memory the context needs, and it means I need to correct something I said.

**What happened:** At 256K, the context cache (the KV cache) needed **8 GiB**. That's the `8589934592` bytes in the error. Only about 4 GiB was left after the weights, so the allocation failed. Ollama also tried moving the vision projector to the CPU to free up space, which still wasn't enough. Nothing is broken; the server only refused to load at that size.

**My correction:** I said the growth from 4K to 32K was "under about half a gigabyte." The real cache cost works out to about **1 GiB at 32K** (8 GiB ÷ 8). `ps` rounds to whole GB, so it showed 17 GB both times and hid the increase. The architecture point still holds: a conventional 27B model would need several times more cache at 256K. But "context is nearly free" was wrong. It costs about 32 KB per token.

**How to reach 256K:** quantize the cache. Ollama can store it at 8 bits instead of 16, which cuts it in half to about 4 GiB at 256K. That's right at the limit of what's free, so it may or may not fit. The quality cost of an 8-bit cache is usually negligible. Your server log showed `OLLAMA_FLASH_ATTENTION:false`, and Ollama only quantizes the cache with flash attention on, so we'll turn on both.

**Step 7c:** In the **server window**, stop the server with **Ctrl+C**, then start it again with both settings:

```powershell
$env:OLLAMA_FLASH_ATTENTION="1"
$env:OLLAMA_KV_CACHE_TYPE="q8_0"
.\ollama.exe serve
```

In the first `server config` line it prints, confirm that you see `OLLAMA_FLASH_ATTENTION:true` and `OLLAMA_KV_CACHE_TYPE:q8_0`, and tell me whether both are there. Then we'll retry 256K. If it still doesn't fit, 128K will, since that would need only about 2 GiB.

### Ed

*(Server restart log; key lines shown.)*

```
PS C:\Users\edburns\Downloads\ollama-windows-arm64> $env:OLLAMA_FLASH_ATTENTION="1"
PS C:\Users\edburns\Downloads\ollama-windows-arm64> $env:OLLAMA_KV_CACHE_TYPE="q8_0"
PS C:\Users\edburns\Downloads\ollama-windows-arm64> .\ollama.exe serve
msg="server config" env="map[... OLLAMA_CONTEXT_LENGTH:0 ... OLLAMA_FLASH_ATTENTION:true ... OLLAMA_KV_CACHE_TYPE:q8_0 ...]"
msg="Listening on 127.0.0.1:11434 (version 0.32.3)"
msg="model list cache hydration complete" models=2 failures=0
msg="inference compute" ... library=CUDA compute=12.1 ... libdirs=ollama,cuda_v13 driver=13.4 ... type=iGPU total="21.9 GiB" available="21.7 GiB"
msg="vram-based default context" total_vram="21.9 GiB" default_num_ctx=4096
```

### Claude

Both settings are active: `OLLAMA_FLASH_ATTENTION:true` and `OLLAMA_KV_CACHE_TYPE:q8_0`. The GPU detection is unchanged, with 21.7 GiB available, and both models are still listed.

**Step 7d:** In your **first** window, retry 256K:

```powershell
.\ollama.exe run qwen3.6:27b --verbose
```

At the `>>>` prompt:

```
/set nothink
/set parameter num_ctx 262144
```

Make sure you're back at `>>>`, not `...`, then ask a short question. The load will take a minute or so. Then:

- **If it answers:** send me the eval rate, type `/bye`, and run `.\ollama.exe ps` right away.
- **If it runs out of memory again:** send me the error. The next step is 128K, which needs only about 2 GiB of cache at 8 bits.

### Ed

Failed again:

```
PS C:\Users\edburns\Downloads\ollama-windows-arm64> .\ollama.exe run qwen3.6:27b --verbose
>>> /set nothink
Set 'nothink' mode.
>>> /set parameter num_ctx 262144
Set parameter 'num_ctx' to '262144'
>>> Explain unified memory in two sentences.
Error: 500 Internal Server Error: llama-server startup failed after projector CPU offload retry: llama-server reported out-of-memory during startup: cudaMalloc failed: out of memory
alloc_tensor_range: failed to allocate CUDA0 buffer of size 431456256
llama_init_from_model: failed to initialize the context: failed to allocate buffer for rs cache
```

### Claude

That's progress. The 8-bit cache fixed the first problem: the 4 GiB context cache now fits. The failure moved to the **`rs cache`**, a separate buffer of about **0.4 GB** (`431456256` bytes) for the recurrent state of Qwen3.6's linear-attention layers. So at 256K you're roughly **0.4 GB short**.

There are two ways to get the rest of the way. Locking in a working setup first is the better order:

1. **Lock in 128K now.** That needs only about 2 GiB of cache at 8 bits, which leaves about 2 GiB of headroom. 128K is a very large context: it holds a few hundred pages of text or a sizable codebase.
2. **Then, optionally, chase 256K** with one of these:
   - Close GPU-using apps like Edge, which are holding about 1 GB of GPU memory per the earlier `nvidia-smi` output.
   - Switch the cache to 4-bit (`q4_0`), which halves it again to about 2 GiB at 256K. Answer quality can drop somewhat at very long contexts.

**Step 7e:** At the `>>>` prompt, which should still be open, run:

```
/set parameter num_ctx 131072
```

Ask your short question, send me the eval rate, type `/bye`, and run `.\ollama.exe ps` right away.

### Ed

It's not still open. It crashed.

### Claude

Then start a new session. The server is still running with the 8-bit cache settings, so you only need to restart the client:

```powershell
.\ollama.exe run qwen3.6:27b --verbose
```

At the `>>>` prompt:

```
/set nothink
/set parameter num_ctx 131072
```

Then ask your short question, send me the eval rate, type `/bye`, and run `.\ollama.exe ps` right away.

### Ed

This is taking a while again:

```
... /set parameter num_ctx 131072
Set parameter 'num_ctx' to '131072'
```

### Claude

Same situation as last time. The `...` prompt means Ollama is waiting for more input in multi-line mode, so nothing is loading yet. It most likely happens when the two `/set` lines are pasted together.

Press **Enter** until you get the `>>>` prompt back, then type your short question. The model will only start loading at 128K once you send it. To avoid this next time, type or paste the `/set` commands one at a time.

### Ed

If you want me to paste them one at a time, give me separate copy widgets.

### Claude

Paste these one at a time, pressing Enter after each, and wait for the `>>>` prompt before the next one.

1.
```
/set nothink
```

2.
```
/set parameter num_ctx 131072
```

3.
```
Explain unified memory in two sentences.
```

After it answers, send me the eval rate, then:

4.
```
/bye
```

5.
```powershell
.\ollama.exe ps
```

### Ed

Still failed:

```
>>> Explain unified memory in two sentences.
Error: 500 Internal Server Error: llama-server startup failed after projector CPU offload retry: llama-server reported out-of-memory during startup: cudaMalloc failed: out of memory
alloc_tensor_range: failed to allocate CUDA0 buffer of size 536870912
llama_init_from_model: failed to initialize the context: failed to allocate buffer for kv cache
```

### Claude

This result doesn't fit the arithmetic, and that's informative. A moment ago the 256K attempt **successfully allocated a 4 GiB cache** and only failed on the extra 0.4 GB after it. Now 128K, which needs about half that cache, fails on a 512 MB piece. Less memory is free now than there was a few minutes ago.

My best guess is that the crashed attempts left **orphaned `llama-server` processes** still holding GPU memory. Each failed load may have left a little more memory in use.

**Step 7f:** In your first window, run:

```powershell
nvidia-smi
```

Send me the output. I'm looking at the **Memory-Usage** figure, which was 1,013 MiB when the machine was idle, and at whether any `llama-server` or `ollama` processes appear in the process list. If they do, they're holding the memory we need.

### Ed

```
| NVIDIA-SMI 616.62                 KMD Version: 616.62        CUDA UMD Version: 13.4     |
|   0  NVIDIA RTX Spark N1X (61...  WDDM  |   0000000F:01:00.0  On |                  N/A |
| N/A   42C    P8              1W /  N/A  |     605MiB /  14784MiB |      6%      Default |
```

*(Process list: only Windows shell, Edge, Terminal, and similar desktop processes. No llama-server or ollama entries.)*

### Claude

My guess was wrong. GPU memory use is down to **605 MiB**, lower than the idle baseline, and no `llama-server` processes are holding the dedicated GPU memory.

The likely explanation is the other part of the GPU's budget. Ollama's 21.9 GiB figure is the **14.4 GiB dedicated** to the GPU plus about **7.5 GiB it borrows from Windows' share of RAM**. The borrowed part depends on how much system RAM is free at that moment. A 16.5 GB model doesn't fit in the 14.4 GiB dedicated portion, so these loads rely on borrowed system RAM. Anything taking up system RAM, such as Edge, Teams, or a leftover process from the crashed attempts, shrinks what can be borrowed. That would explain why 256K got further earlier than 128K did now.

**Step 7g:** In your first window, run this. It's one command, so paste it all at once:

```powershell
Get-Process | Where-Object { $_.Name -match 'llama|ollama' } | Select-Object Name, Id, @{n='RAM_GB';e={[math]::Round($_.WorkingSet64/1GB,2)}}; "Free RAM (GB): " + [math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB,2)
```

Send me the output. It lists any Ollama or `llama-server` processes with the RAM each one holds, plus Windows' free RAM.

### Ed

```
Name     Id RAM_GB
----     -- ------
ollama 8884   0.07
Free RAM (GB): 9.69
```

### Claude

There are no orphaned processes. The only Ollama process is the server, using 0.07 GB, and **9.69 GB of RAM is free** on the Windows side, so nothing has leaked.

That means I can't fully explain the failures from these numbers. Earlier, 32K worked with the full-size 16-bit cache (about 1 GiB). Now 128K with the 8-bit cache (about 2 GiB) fails, even though the 256K attempt managed to allocate 4 GiB before failing. The most likely explanation is how Windows decides how much shared memory the GPU can borrow at a given moment, but I can't confirm that from here. Rather than keep guessing, I'll find the working limit by measuring.

**Step 7h:** Try 64K. That's twice what already worked, with a cache of about 1 GiB at 8 bits. Start a new session:

```powershell
.\ollama.exe run qwen3.6:27b --verbose
```

Then paste these one at a time, waiting for `>>>` each time:

```
/set nothink
```

```
/set parameter num_ctx 65536
```

```
Explain unified memory in two sentences.
```

If it answers, send me the eval rate, then:

```
/bye
```

```powershell
.\ollama.exe ps
```

If 64K works, we'll close Edge and other heavy apps and retry 128K to see whether freeing system RAM makes the difference.

### Ed

Because I have synergy, and it supports copy/paste, I am running our chat in Edge on another machine.

I quit all the Edge windows, but that's usually not enough to stop the whole Edge. Give me steps to fully stop edge and verify it is stopped.

### Claude

Edge keeps running after its windows close because of two settings: **Startup boost**, which preloads Edge at sign-in, and **background apps and extensions**. Here's how to stop it and keep it stopped.

**1. Stop all Edge processes:**

```powershell
Get-Process msedge -ErrorAction SilentlyContinue | Stop-Process -Force
```

**2. Verify it's stopped:**

```powershell
Get-Process msedge -ErrorAction SilentlyContinue
```

If this returns nothing, Edge is fully stopped.

**3. Keep it from restarting on its own (optional).** Do this only if you plan to use Edge on this machine again. Open Edge, go to `edge://settings/system`, and turn off both **Startup boost** and **Continue running background extensions and apps when Microsoft Edge is closed**. Then repeat step 1.

The `msedgewebview2` processes in the earlier `nvidia-smi` list are a different component. Windows, Teams, Widgets, and other apps use them to display web content. Leave them running, since stopping them can break those apps, and they use much less memory than Edge itself.

After that, check free RAM again:

```powershell
"Free RAM (GB): " + [math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB,2)
```

and then run the 64K test from step 7h.

### Ed

```
>>> Explain unified memory in two sentences.
Unified memory is an architecture that treats the system RAM and GPU memory as a single, unified pool of memory
accessible to both the CPU and GPU. This design allows data to be seamlessly shared without the need for expensive
and time-consuming transfers between separate memory spaces, significantly improving performance and efficiency in
graphics-intensive tasks.

total duration:       30.1078399s
load duration:        27.3194775s
prompt eval count:    20 token(s)
prompt eval duration: 362.02ms
prompt eval rate:     55.25 tokens/s
eval count:           62 token(s)
eval duration:        2.378073s
eval rate:            26.07 tokens/s
```

### Claude

64K works. With thinking off, the answer took **2.4 seconds** for 62 tokens, compared with 17–37 seconds when it was thinking. At **26 tokens/s** it's slightly slower than at 32K, but that's within normal variation.

**Step 7i:** Confirm it's still fully on the GPU:

```
/bye
```

```powershell
.\ollama.exe ps
```

Send me the `ps` line. If it says `100% GPU`, we'll try 128K again now that Edge is closed.

### Ed

```
PS C:\Users\edburns\Downloads\ollama-windows-arm64> .\ollama.exe ps
NAME           ID              SIZE     PROCESSOR    CONTEXT    UNTIL
qwen3.6:27b    bcbdbd4bcf86    17 GB    100% GPU     65536      3 minutes from now
```

### Claude

64K is fully on the GPU, so you have a **working configuration: Qwen3.6 27B, 4-bit, 64K context, about 26–30 tokens/s, 100% GPU.** Even if 128K fails, that setup is ready to use.

**Step 7j:** Retry 128K now that Edge is closed:

```powershell
.\ollama.exe run qwen3.6:27b --verbose
```

```
/set nothink
```

```
/set parameter num_ctx 131072
```

```
Explain unified memory in two sentences.
```

If it answers, send me the eval rate, then:

```
/bye
```

```powershell
.\ollama.exe ps
```

If it fails with out-of-memory again, send me the error. That would tell us 64K is the reliable limit for this 32 GB configuration, and freeing more RAM won't change it.

### Ed

Still failed at 128.

```
PS C:\Users\edburns\Downloads\ollama-windows-arm64> .\ollama.exe run qwen3.6:27b --verbose
>>> /set nothink
Set 'nothink' mode.
>>> /set parameter num_ctx 131072
Set parameter 'num_ctx' to '131072'
>>> Explain unified memory in two sentences.
Error: 500 Internal Server Error: llama-server startup failed after projector CPU offload retry: llama-server reported out-of-memory during startup: cudaMalloc failed: out of memory
alloc_tensor_range: failed to allocate CUDA0 buffer of size 536870912
llama_init_from_model: failed to initialize the context: failed to allocate buffer for kv cache
```

### Claude

Then **64K is the reliable limit** on this 32 GB machine with this setup. I don't know exactly why 128K fails when the 256K attempt got further. It's most likely in how Windows lets the GPU borrow shared memory. But the result is consistent: 128K has failed twice, and 64K worked both times you tried.

For perspective, 64K tokens is roughly 150–200 pages of text, or a mid-sized codebase. That's plenty for most local work. Getting past it would mean trading something away: a 4-bit context cache, which costs some quality on long inputs, or a 64 GB machine. If you ever spend one of your questions to John, "how did you get 256K on 32 GB?" would be a good one, since he may have a setting we haven't found.

**Step 8:** Make the working configuration permanent, so you don't have to set it each session. Run these one at a time:

```powershell
[Environment]::SetEnvironmentVariable("OLLAMA_FLASH_ATTENTION", "1", "User")
```

```powershell
[Environment]::SetEnvironmentVariable("OLLAMA_KV_CACHE_TYPE", "q8_0", "User")
```

```powershell
[Environment]::SetEnvironmentVariable("OLLAMA_CONTEXT_LENGTH", "65536", "User")
```

Then stop the server with **Ctrl+C**, close both PowerShell windows, open a new one, and start the server again:

```powershell
cd C:\Users\edburns\Downloads\ollama-windows-arm64
.\ollama.exe serve
```

Check that the `server config` line shows `OLLAMA_FLASH_ATTENTION:true`, `OLLAMA_KV_CACHE_TYPE:q8_0`, and `OLLAMA_CONTEXT_LENGTH:65536`, and tell me whether all three are there.

### Ed

*(Server restart log; key lines shown.)*

```
PS C:\Users\edburns\Downloads\ollama-windows-arm64> .\ollama.exe serve
msg="server config" env="map[... OLLAMA_CONTEXT_LENGTH:65536 ... OLLAMA_FLASH_ATTENTION:true ... OLLAMA_KV_CACHE_TYPE:q8_0 ...]"
msg="total blobs: 5"
msg="Listening on 127.0.0.1:11434 (version 0.32.3)"
msg="inference compute" ... library=CUDA compute=12.1 ... type=iGPU total="21.9 GiB" available="21.7 GiB"
msg="vram-based default context" total_vram="21.9 GiB" default_num_ctx=4096
```

### Claude

All three settings are in place: `OLLAMA_CONTEXT_LENGTH:65536`, `OLLAMA_FLASH_ATTENTION:true`, and `OLLAMA_KV_CACHE_TYPE:q8_0`. They now persist across terminal sessions and reboots.

The log line `default_num_ctx=4096` is Ollama's built-in fallback. Your `OLLAMA_CONTEXT_LENGTH` setting should override it, and the next step checks that.

**Step 9 (final check):** In a second window, run the model **without** setting `num_ctx`:

```powershell
cd C:\Users\edburns\Downloads\ollama-windows-arm64
```

```powershell
.\ollama.exe run qwen3.6:27b --verbose
```

```
/set nothink
```

```
Explain unified memory in two sentences.
```

```
/bye
```

```powershell
.\ollama.exe ps
```

If `ps` shows **`100% GPU`** and **`65536`** under CONTEXT, everything works with no manual setup. The only cleanup left after that is moving Ollama out of Downloads and adding it to your PATH.

### Ed

Wow, it came right back with the answer:

```
>>> Explain unified memory in two sentences.
Unified Memory is a system architecture that allows the CPU and GPU to share a single, coherent pool of physical
memory rather than requiring separate, independent memory spaces. This design eliminates the need for explicit
data copying between processors, thereby simplifying programming and improving performance for workloads that
require frequent data exchange.

total duration:       3.2496582s
load duration:        262.268ms
prompt eval count:    20 token(s)
prompt eval duration: 346.556ms
prompt eval rate:     57.71 tokens/s
eval count:           60 token(s)
eval duration:        2.627966s
eval rate:            22.83 tokens/s
```

### Claude

About 3 seconds from question to answer, with thinking off, is what you can expect for short questions from now on.

The **0.26 s load time** is a little surprising, since a fresh 27B load has taken about 25 seconds each time. The model may already have been loaded, or Windows may still have had the file cached in memory. The `ps` output will settle it either way.

Please send me the result of:

```
/bye
```

```powershell
.\ollama.exe ps
```

I'm checking for **`100% GPU`** and **`65536`** under CONTEXT.

### Ed

```
PS C:\Users\edburns\Downloads\ollama-windows-arm64> .\ollama.exe ps
NAME           ID              SIZE     PROCESSOR    CONTEXT    UNTIL
qwen3.6:27b    bcbdbd4bcf86    17 GB    100% GPU     65536      4 minutes from now
```

### Claude

The setup is complete and confirmed:

- **Model:** Qwen3.6 27B, 4-bit (Q4_K_M), the model John recommended
- **Runtime:** native ARM64 Ollama 0.32.3 on CUDA 13.4, running **100% on the GPU**
- **Context:** 64K tokens by default, using flash attention and an 8-bit context cache, with no per-session setup
- **Speed:** about 23–30 tokens/s, with roughly 3-second answers when thinking is off

You've gone from never having run a local model to running a 27B model on a laptop. The one thing that didn't hold up was John's 256K context, which hit the memory ceiling of the 32 GB configuration. That's a clean, specific question for him if you want to spend one.

The remaining step is housekeeping: move the Ollama folder out of Downloads to somewhere permanent and add it to your PATH, so you can type `ollama` from any directory. Want to do that next, or should I first write up the working recipe as a comment on F3-3045 so it's ready for the tutorial?

### Ed

Let's move it to the standard place.

### Claude

The official Ollama installer puts it in **`%LOCALAPPDATA%\Programs\Ollama`**, so we'll use the same location. Tools and docs that look for Ollama expect it there.

**Step 1:** Stop the server with **Ctrl+C** in the server window, since the files can't be moved while it's running. Then, in either window, run:

```powershell
Move-Item "$env:USERPROFILE\Downloads\ollama-windows-arm64" "$env:LOCALAPPDATA\Programs\Ollama"
```

Then confirm it moved:

```powershell
Get-ChildItem "$env:LOCALAPPDATA\Programs\Ollama" | Select-Object Name
```

Send me that listing. You should see `ollama.exe` and a `lib` folder, or something similar, directly inside `Ollama`, not inside a nested `ollama-windows-arm64` folder.

### Ed

Make sense of this output:

```
PS C:\Users\edburns\Downloads\ollama-windows-arm64> Move-Item "$env:USERPROFILE\Downloads\ollama-windows-arm64" "$env:LOCALAPPDATA\Programs\Ollama"
Move-Item: Cannot move item because the item at 'C:\Users\edburns\Downloads\ollama-windows-arm64' is in use.
PS C:\Users\edburns\Downloads\ollama-windows-arm64> cd
PS C:\Users\edburns> Move-Item "$env:USERPROFILE\Downloads\ollama-windows-arm64" "$env:LOCALAPPDATA\Programs\Ollama"
Move-Item: Could not find a part of the path.
```

### Claude

There are two separate problems.

1. **"in use":** The source folder was the current directory of your PowerShell window. Windows won't move a folder that a process has open as its working directory. Running `cd` to go home fixed that in this window. Your **other** window, the one where the server ran, is probably still inside that folder, so run `cd ~` there too.
2. **"Could not find a part of the path":** This one is about the destination. On a fresh machine, the `Programs` folder under `%LOCALAPPDATA%` doesn't exist yet, because nothing has been installed there. `Move-Item` won't create missing parent folders.

**Step 1 (retry):** After running `cd ~` in the other window, run these in order:

```powershell
New-Item -ItemType Directory -Force "$env:LOCALAPPDATA\Programs" | Out-Null
```

```powershell
Move-Item "$env:USERPROFILE\Downloads\ollama-windows-arm64" "$env:LOCALAPPDATA\Programs\Ollama"
```

```powershell
Get-ChildItem "$env:LOCALAPPDATA\Programs\Ollama" | Select-Object Name
```

Send me the listing.

### Ed

```
PS C:\Users\edburns> New-Item -ItemType Directory -Force "$env:LOCALAPPDATA\Programs" | Out-Null
PS C:\Users\edburns> Move-Item "$env:USERPROFILE\Downloads\ollama-windows-arm64" "$env:LOCALAPPDATA\Programs\Ollama"
PS C:\Users\edburns> Get-ChildItem "$env:LOCALAPPDATA\Programs\Ollama" | Select-Object Name

Name
----
lib
ollama.exe
```

### Claude

The move worked: `ollama.exe` and `lib` are directly inside `%LOCALAPPDATA%\Programs\Ollama`, with no extra nested folder.

**Step 2:** Add that folder to your user PATH. This command only appends the folder if it isn't already there, and it leaves the rest of your PATH unchanged:

```powershell
$p = [Environment]::GetEnvironmentVariable("Path","User"); $d = "$env:LOCALAPPDATA\Programs\Ollama"; if (($p -split ';') -notcontains $d) { [Environment]::SetEnvironmentVariable("Path", ($p.TrimEnd(';') + ";" + $d), "User") }
```

Then **close all PowerShell windows**, open a new one, and run from your home folder:

```powershell
ollama --version
```

Send me the output. `client version is 0.32.3` without the `.\` prefix means the PATH change worked. The "could not connect" warning is expected because the server isn't running yet.

### Ed

```
PS C:\Users\edburns> ollama --version
Warning: could not connect to a running Ollama instance
Warning: client version is 0.32.3
```

### Claude

PATH is working: `ollama` runs from your home folder without the `.\` prefix.

To start everything from now on:

1. In one window, run `ollama serve`.
2. In another, run `ollama run qwen3.6:27b`.

Your downloaded models are stored separately in `C:\Users\edburns\.ollama\models`, so moving the program didn't affect them. Your three performance settings are user environment variables, so they still apply as well.

Since you installed from the zip rather than the installer, the server doesn't start automatically when Windows boots. Keeping that manual is reasonable on a 32 GB machine, because a loaded 27B model uses about 17 GB. I can set up auto-start at login if you'd like it, or write up today's working recipe as a comment on F3-3045 for the tutorial.

### Ed

Are you able to post attachments to a JIRA issue?

### Claude

*[Checked the Atlassian connector: found the `uploadAttachmentToJiraIssue` operation]*

Partly. Jira's attachment upload happens in two phases:

1. I request an **upload command**, which is a `curl`-style command that sends the file's bytes to Atlassian's media service and returns a file ID.
2. I give Jira that file ID to attach the file to the issue, or to embed it in a comment.

I can do phase 2 myself. Phase 1 needs a shell that can reach Atlassian over the network, and network access is turned off in my workspace for this account, so the command wouldn't run from my side.

Here's what that means in practice:

- **Files on your machine, like screenshots or logs:** I generate the upload command, you run it in PowerShell and paste back the file ID, and I attach the file. It takes one round trip.
- **Files I create here, like a write-up:** I'd send the file to you, you'd save it, and then we'd follow the same steps. For text, it's simpler for me to post the content directly as a comment, the way I did on F3-3040, since that needs no upload.

For the F3-3045 recipe, a comment is the simplest option. If you'd also like screenshots attached, such as the `ollama ps` output or the Activation page, the two-step upload works for those.

### Ed

Give me our entire chat as correctly formatted markdown I can download. Include all requests and responses. I will attach it to 3045.

### Claude

*[Produced this file.]*

---

## Appendix: The working recipe (summary)

**Hardware:** MSI Prestige N16 Flip AI+ (pre-release unit), NVIDIA RTX Spark N1X (20-core CPU, 6,144-core Blackwell GPU), 32 GB unified memory, Windows 11 Enterprise 26H1 on Arm.

**Result:** Qwen3.6 27B (Q4_K_M) on native ARM64 Ollama 0.32.3, CUDA 13.4, 100% GPU, 64K context, about 23–30 tokens/s.

1. Verify the driver and GPU: `nvidia-smi` (driver 616.62, CUDA 13.4).
2. Download `ollama-windows-arm64.zip` (v0.32.3) from the Ollama GitHub release linked on NVIDIA's RTX Spark porting page.
3. Extract it to `%LOCALAPPDATA%\Programs\Ollama` (create `%LOCALAPPDATA%\Programs` first if it doesn't exist) and add that folder to the user PATH.
4. Set user environment variables:
   - `OLLAMA_FLASH_ATTENTION=1`
   - `OLLAMA_KV_CACHE_TYPE=q8_0`
   - `OLLAMA_CONTEXT_LENGTH=65536`
5. Start the server: `ollama serve`. Confirm the log shows `library=CUDA` and `type=iGPU` with about 21.9 GiB total.
6. Smoke test: `ollama run llama3.2:1b --verbose` (expect over 100 tokens/s).
7. Pull the model: `ollama pull qwen3.6:27b`, then `ollama show qwen3.6:27b` (expect Q4_K_M, 262144 context).
8. Run it: `ollama run qwen3.6:27b --verbose`. Use `/set nothink` for quick answers.
9. Validate: `ollama ps` should show `100% GPU` and `65536`.

**Limits found:** 128K and 256K contexts failed with CUDA out-of-memory errors on the 32 GB configuration, even with an 8-bit KV cache and Edge closed. The 256K attempt allocated the 4 GiB KV cache but failed on the ~0.4 GB recurrent-state ("rs") cache. Open question for John Davies: how he reaches 256K on 32 GB.

**Gotchas:**
- Paste Ollama `/set` commands one at a time. Pasting several at once leaves the client at a `...` multi-line prompt that looks like a hang.
- Qwen3.6's thinking mode can loop on trivial prompts; `/set nothink` avoids it.
- A fresh Windows install blocks PowerShell profiles; `Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned` fixes it.
- Windows won't move a folder that a terminal is using as its current directory, and `Move-Item` won't create missing parent folders.
