"""Rebuild Folio's Core ML sky model from the pinned upstream ncnn release.

Run with Python 3.12 and coremltools 9.0. This is a maintainer tool only.
"""
import hashlib
from pathlib import Path
from urllib.request import urlopen

from coremltools.models import datatypes
from coremltools.models.neural_network import NeuralNetworkBuilder
from coremltools.proto import FeatureTypes_pb2
import numpy as np


REVISION = "1f7811b32b64ddc957269defff84bc87a3f0b74f"
REPO = "xiongzhu666/Sky-Segmentation-and-Post-processing"
OUTPUT = Path(__file__).resolve().parents[1] / "Sources/FolioRender/SkyModel"


def fetch(name, checksum):
    with urlopen(f"https://raw.githubusercontent.com/{REPO}/{REVISION}/{name}", timeout=30) as response:
        data = response.read()
    if hashlib.sha256(data).hexdigest() != checksum:
        raise ValueError(f"Unexpected contents for {name}")
    return data


def convert(graph, weights):
    model = NeuralNetworkBuilder(
        [("photo", datatypes.Array(3, 384, 384))], [("sky", datatypes.Array(1, 384, 384))]
    )
    model.set_pre_processing_parameters(image_input_names=["photo"], image_scale=1 / 255)
    mean = np.array([0.485, 0.456, 0.406])
    std = np.array([0.229, 0.224, 0.225])
    model.add_scale("normalize", 1 / std, -mean / std, True, "photo", "input.1", [3], [3])

    # The ncnn graph stores FP16 convolution kernels in Core ML's native
    # [out, in, height, width] order, followed by FP32 biases.
    offset = 0
    aliases = {}
    sizes = {'input.1': 384}
    for line in graph.splitlines()[2:]:
        kind, name, n, m, *rest = line.split()
        n, m = int(n), int(m)
        inputs = [aliases.get(i, i) for i in rest[:n]]
        outputs = rest[n:n + m]
        args = dict(map(int, pair.split("=")) for pair in rest[n + m:])
        output = outputs[0]
        if kind == "Input":
            continue
        sizes[output] = sizes[inputs[0]]
        if kind == "Split":
            aliases.update(dict.fromkeys(outputs, inputs[0]))
        elif kind == "Convolution":
            channels, size, count = args[0], args[1], args[6]
            assert weights[offset:offset + 4] == bytes.fromhex("476b3001") and args[5] == 1
            offset += 4
            kernel = weights[offset:offset + 2 * count]
            offset += 2 * count
            bias = np.frombuffer(weights, "<f4", channels, offset)
            offset += 4 * channels
            activation = args.get(9)
            target = name + "_raw" if activation else output
            model.add_convolution(
                name, count // (channels * size * size), channels, size, size, 1, 1, "same", 1,
                np.zeros((size, size, count // (channels * size * size), channels)), bias, True,
                input_name=inputs[0], output_name=target, dilation_factors=[args.get(2, 1)] * 2,
            )
            field = model.nn_spec.layers[-1].convolution.weights
            field.ClearField("floatValue")
            field.float16Value = kernel
            bias_field = model.nn_spec.layers[-1].convolution.bias
            bias_field.ClearField("floatValue")
            bias_field.float16Value = bias.astype("<f2").tobytes()
            if activation:
                model.add_activation(name + "_activation", {1: "RELU", 4: "SIGMOID"}[activation], target, output)
        elif kind == "Pooling":
            sizes[output] //= 2
            model.add_pooling(name, 2, 2, 2, 2, "MAX", "VALID", inputs[0], output)
        elif kind == "Interp":
            factor = args[3] // sizes[inputs[0]]
            sizes[output] = args[3]
            model.add_upsample(name, factor, factor, inputs[0], output, mode="BILINEAR",
                               linear_upsample_mode="ALIGN_CORNERS_FALSE")
        elif kind in ("BinaryOp", "Concat"):
            model.add_elementwise(name, inputs, output, "ADD" if kind == "BinaryOp" else "CONCAT")
        elif kind != "Sigmoid":
            raise ValueError(kind)

    # Only the fused probability map is used. Omit the six auxiliary predictions.
    assert offset == len(weights)
    model.add_scale("coverage", np.array([255.0]), None, False, "1959", "sky")
    spec = model.spec
    spec.specificationVersion = 5
    image = spec.description.output[0].type.imageType
    image.colorSpace = FeatureTypes_pb2.ImageFeatureType.GRAYSCALE
    image.width = image.height = 384
    spec.description.metadata.author = "xiongzhu666"
    spec.description.metadata.shortDescription = f"Sky segmentation, https://github.com/{REPO}/tree/{REVISION}"
    return spec


if __name__ == "__main__":
    graph = fetch("skysegsmall_sim-opt-fp16.param", "7af3523130445db42d94503558c08ce991932f843b92e4e921c99d732768895e")
    weights = fetch("skysegsmall_sim-opt-fp16.bin", "ff1e18f71dc0a0cf8a56b634c59f68d296deffd015cbed27a6d5e302f991faf2")
    notice = fetch("LICENSE", "d5bf18adf43d9688ed2908a916fe707882acc844cb51a393c91213d87bbf43ca")
    spec = convert(graph.decode(), weights)
    spec.description.metadata.license = notice.decode()
    OUTPUT.mkdir(exist_ok=True)
    (OUTPUT / "Sky.mlmodel").write_bytes(spec.SerializeToString(deterministic=True))
    (OUTPUT / "LICENSE.txt").write_bytes(notice)
